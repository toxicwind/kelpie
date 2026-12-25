import qs.modules.common
import qs.modules.common.models
import qs.modules.common.functions
import QtQuick
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Io
pragma Singleton
pragma ComponentBehavior: Bound

/**
 * Provides a list of wallpapers and an "apply" action that calls the
 * orientation-aware pipeline (apply-wallpaper-oriented.ts, Bun): per-monitor
 * wallpaper rendering + Material color regen. Pretty much a limited file
 * browsing service.
 */
Singleton {
    id: root

    property string thumbgenScriptPath: `${FileUtils.trimFileProtocol(Directories.scriptPath)}/thumbnails/thumbgen-venv.sh`
    property string generateThumbnailsMagickScriptPath: `${FileUtils.trimFileProtocol(Directories.scriptPath)}/thumbnails/generate-thumbnails-magick.sh`
    // Orientation-aware apply pipeline (2026-09-15, Bun port 2026-09-19):
    // renders per-monitor crops, writes background.wallpaperPathsJson,
    // regenerates the Material color scheme -- sequentially, so config.json
    // writers never race. (.sh removed after live verification.)
    property string orientedApplyScriptPath: `${FileUtils.trimFileProtocol(Directories.scriptPath)}/colors/apply-wallpaper-oriented.ts`
    // Smart pick (2026-09-19): e621 native community tags via md5 lookup
    // (per-directory sidecar cache; filename heuristics when no md5 match),
    // furry-male focused. WD-ViT tagger dropped per Chris — e621's tags are
    // more maximal than local inference. Falls back to randomFromCurrentFolder.
    property string smartPickScriptPath: `${FileUtils.trimFileProtocol(Directories.scriptPath)}/colors/wallpaper-ml/pick-smart.ts`
    property alias directory: folderModel.folder
    readonly property string effectiveDirectory: FileUtils.trimFileProtocol(folderModel.folder.toString())
    property url defaultFolder: Qt.resolvedUrl(`${Directories.pictures}/Wallpapers`)
    property alias folderModel: folderModel // Expose for direct binding when needed
    property string searchQuery: ""
    readonly property list<string> extensions: [ // TODO: add videos
        "jpg", "jpeg", "png", "webp", "avif", "bmp", "svg"
    ]
    property list<string> wallpapers: [] // List of absolute file paths (without file://)
    readonly property bool thumbnailGenerationRunning: thumbgenProc.running
    property real thumbnailGenerationProgress: 0

    signal changed()
    signal thumbnailGenerated(directory: string)
    signal thumbnailGeneratedFile(filePath: string)

    function load () {} // For forcing initialization
    
    function openFallbackPicker(darkMode = Appearance.m3colors.darkmode) {
        // Old switchwall.sh prompted via kdialog internally; replicate the
        // prompt here and route the choice through the new pipeline.
        fallbackProc.darkMode = darkMode;
        fallbackProc.exec(["kdialog", "--getopenfilename", root.effectiveDirectory, "--title", "Choose wallpaper"]);
    }

    Process {
        id: fallbackProc
        property bool darkMode: Appearance.m3colors.darkmode
        stdout: StdioCollector {
            onStreamFinished: {
                const chosen = text.trim();
                if (chosen.length > 0) root.apply(chosen, fallbackProc.darkMode);
            }
        }
    }

    function apply(path, darkMode = Appearance.m3colors.darkmode) {
        if (!path || path.length === 0) return;
        Quickshell.execDetached(["bun", root.orientedApplyScriptPath, path, darkMode ? "dark" : "light"]);
        root.changed()
    }

    Process {
        id: selectProc
        property string filePath: ""
        property bool darkMode: Appearance.m3colors.darkmode
        function select(filePath, darkMode = Appearance.m3colors.darkmode) {
            selectProc.filePath = filePath
            selectProc.darkMode = darkMode
            selectProc.exec(["test", "-d", FileUtils.trimFileProtocol(filePath)])
        }
        onExited: (exitCode, exitStatus) => {
            if (exitCode === 0) {
                setDirectory(selectProc.filePath);
                return;
            }
            root.apply(selectProc.filePath, selectProc.darkMode);
        }
    }

    function select(filePath, darkMode = Appearance.m3colors.darkmode) {
        selectProc.select(filePath, darkMode);
    }

    function randomFromCurrentFolder(darkMode = Appearance.m3colors.darkmode) {
        if (folderModel.count === 0) return;
        const randomIndex = Math.floor(Math.random() * folderModel.count);
        const filePath = folderModel.get(randomIndex, "filePath");
        print("Randomly selected wallpaper:", filePath);
        root.select(filePath, darkMode);
    }

    // e621 tag-ranked pick from the current folder (furry-male focused). Falls back
    // to randomFromCurrentFolder when the script is missing or fails.
    function smartPickFromCurrentFolder(darkMode = Appearance.m3colors.darkmode) {
        smartPickProc.darkMode = darkMode;
        smartPickProc.fellBack = false;
        smartPickProc.exec(["bun", root.smartPickScriptPath, root.effectiveDirectory]);
    }

    Process {
        id: smartPickProc
        property bool darkMode: Appearance.m3colors.darkmode
        property bool fellBack: false
        stdout: StdioCollector {
            onStreamFinished: {
                let picked = "";
                try {
                    const r = JSON.parse(text);
                    if (r && r.path && r.path.length > 0) picked = r.path;
                    else print("[Wallpapers] smart pick returned no path:", text.slice(0, 200));
                } catch (e) {
                    print("[Wallpapers] smart pick parse failed, falling back to random");
                }
                if (picked.length > 0) {
                    print("[Wallpapers] smart pick:", picked);
                    root.select(picked, smartPickProc.darkMode);
                } else if (!smartPickProc.fellBack) {
                    smartPickProc.fellBack = true;
                    root.randomFromCurrentFolder(smartPickProc.darkMode);
                }
            }
        }
        onExited: (exitCode, exitStatus) => {
            if (exitCode !== 0 && !smartPickProc.fellBack) {
                smartPickProc.fellBack = true;
                print("[Wallpapers] smart pick exited", exitCode, "- falling back to random");
                root.randomFromCurrentFolder(smartPickProc.darkMode);
            }
        }
    }

    Process {
        id: validateDirProc
        property string nicePath: ""
        function setDirectoryIfValid(path) {
            validateDirProc.nicePath = FileUtils.trimFileProtocol(path).replace(/\/+$/, "")
            if (/^\/*$/.test(validateDirProc.nicePath)) validateDirProc.nicePath = "/";
            validateDirProc.exec([
                "bash", "-c",
                `if [ -d "${validateDirProc.nicePath}" ]; then echo dir; elif [ -f "${validateDirProc.nicePath}" ]; then echo file; else echo invalid; fi`
            ])
        }
        stdout: StdioCollector {
            onStreamFinished: {
                    root.directory = Qt.resolvedUrl(validateDirProc.nicePath)
                const result = text.trim()
                if (result === "dir") {
                } else if (result === "file") {
                    root.directory = Qt.resolvedUrl(FileUtils.parentDirectory(validateDirProc.nicePath))
                } else {
                    // Ignore
                }
            }
        }
    }
    function setDirectory(path) {
        validateDirProc.setDirectoryIfValid(path)
    }
    function navigateUp() {
        folderModel.navigateUp()
    }
    function navigateBack() {
        folderModel.navigateBack()
    }
    function navigateForward() {
        folderModel.navigateForward()
    }

    // Folder model
    FolderListModelWithHistory {
        id: folderModel
        folder: Qt.resolvedUrl(root.defaultFolder)
        caseSensitive: false
        nameFilters: root.extensions.map(ext => `*${searchQuery.split(" ").filter(s => s.length > 0).map(s => `*${s}*`)}*.${ext}`)
        showDirs: true
        showDotAndDotDot: false
        showOnlyReadable: true
        sortField: FolderListModel.Time
        sortReversed: false
        onCountChanged: {
            root.wallpapers = []
            for (let i = 0; i < folderModel.count; i++) {
                const path = folderModel.get(i, "filePath") || FileUtils.trimFileProtocol(folderModel.get(i, "fileURL"))
                if (path && path.length) root.wallpapers.push(path)
            }
        }
    }

    // Thumbnail generation
    function generateThumbnail(size: string) {
        if (!["normal", "large", "x-large", "xx-large"].includes(size)) throw new Error("Invalid thumbnail size");
        thumbgenProc.directory = root.directory
        thumbgenProc.running = false
        thumbgenProc.command = [
            "bash", "-c",
            `${thumbgenScriptPath} --size ${size} --machine_progress -d ${FileUtils.trimFileProtocol(root.directory)} || ${generateThumbnailsMagickScriptPath} --size ${size} -d ${FileUtils.trimFileProtocol(root.directory)}`,
        ]
        // console.log("[Wallpapers] Updating thumbnails with command ", thumbgenProc.command.join(" "))
        root.thumbnailGenerationProgress = 0
        thumbgenProc.running = true
    }
    Process {
        id: thumbgenProc
        property string directory
        stdout: SplitParser {
            onRead: data => {
                // print("thumb gen proc:", data)
                let match = data.match(/PROGRESS (\d+)\/(\d+)/)
                if (match) {
                    const completed = parseInt(match[1])
                    const total = parseInt(match[2])
                    root.thumbnailGenerationProgress = completed / total
                }
                match = data.match(/FILE (.+)/)
                if (match) {
                    const filePath = match[1]
                    root.thumbnailGeneratedFile(filePath)
                }
            }
        }
        onExited: (exitCode, exitStatus) => {
            // print("[Wallpapers] Thumbnail generation completed with exit code", exitCode)
            root.thumbnailGenerated(thumbgenProc.directory)
        }
    }

    IpcHandler {
        target: "wallpapers"

        function apply(path: string): void {
            root.apply(path);
        }
    }
}

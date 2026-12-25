<script lang="ts">
	import { EMBEDDABLE_SURFACES, SURFACES, SURFACE_GROUPS, probeAllSurfaces, UNKNOWN_HEALTH, type Surface, type SurfaceHealth } from "./lib/surfaces";

	let activeId = $state(EMBEDDABLE_SURFACES[0]?.id ?? "");
	let health = $state(new Map<string, SurfaceHealth>());

	const groups = SURFACE_GROUPS;
	const activeSurface = $derived(SURFACES.find((s) => s.id === activeId));

	let probing = $state(false);
	let lastProbed = $state<Date | null>(null);

	async function probe(): Promise<void> {
		probing = true;
		try {
			health = await probeAllSurfaces();
			lastProbed = new Date();
		} finally {
			probing = false;
		}
	}

	// probe on mount + every 60s (auto refresh, debug mode ON per directive)
	$effect(() => {
		void probe();
		const timer = setInterval(() => void probe(), 60_000);
		return () => clearInterval(timer);
	});

	function statusDot(s: SurfaceHealth): string {
		if (s.status === "up") return "bg-emerald-500";
		if (s.status === "down") return "bg-red-500";
		return "bg-zinc-500";
	}

	function statusText(s: SurfaceHealth): string {
		if (s.status === "up") return `up${s.latencyMs !== undefined ? ` ${s.latencyMs}ms` : ""} · ${s.detail}`;
		if (s.status === "down") return `down · ${s.detail}`;
		return s.detail;
	}

	function openExternal(surface: Surface): void {
		window.open(`${surface.origin}${surface.pagePath ?? "/"}`, "_blank", "noopener");
	}
</script>

<div class="flex h-screen w-screen flex-col bg-zinc-950 text-zinc-200">
	<!-- header: identity + health summary -->
	<header class="flex items-center gap-3 border-b border-zinc-800 px-4 py-2">
		<h1 class="text-lg font-bold tracking-tight text-amber-400">🏔 pens-ui</h1>
		<span class="text-xs text-zinc-500">the master dashboard — one app, every surface</span>
		<div class="ml-auto flex items-center gap-3 text-xs">
			{#if probing}
				<span class="text-zinc-400">probing…</span>
			{:else if lastProbed}
				<span class="text-zinc-500">
					{[...health.values()].filter((h) => h.status === "up").length}/
					{SURFACES.length} up · probed {lastProbed.toLocaleTimeString()}
				</span>
			{/if}
			<button
				class="rounded border border-zinc-700 px-2 py-1 hover:bg-zinc-800"
				onclick={() => void probe()}>re-probe</button
			>
		</div>
	</header>

	<!-- tab strip, grouped -->
	<nav class="flex flex-wrap items-center gap-x-3 gap-y-1 border-b border-zinc-800 px-3 py-1.5">
		{#each groups as group (group)}
			{@const groupSurfaces = SURFACES.filter((s) => s.group === group)}
			{#if groupSurfaces.length > 0}
				<div class="flex items-center gap-1">
					<span class="mr-1 select-none text-[10px] uppercase tracking-wider text-zinc-600">{group}</span>
					{#each groupSurfaces as s (s.id)}
						<button
							class="flex items-center gap-1.5 rounded px-2 py-1 text-xs transition-colors {activeId === s.id
								? 'bg-amber-500/20 text-amber-300'
								: 'text-zinc-400 hover:bg-zinc-800'}"
							title={`${s.label} — ${s.description}${s.origin ? ` (${s.origin}${s.pagePath ?? '/'})` : ''}`}
							onclick={() => (activeId = s.id)}
						>
							<span class={`h-1.5 w-1.5 rounded-full ${statusDot(health.get(s.id) ?? UNKNOWN_HEALTH)}`}
							></span>
							{s.label}
						</button>
					{/each}
				</div>
			{/if}
		{/each}
	</nav>

	<!-- main pane -->
	<main class="min-h-0 flex-1">
		{#if activeSurface}
			{#if activeSurface.kind === "api"}
				<div class="flex h-full flex-col items-center justify-center gap-4 p-8 text-center">
					<p class="text-xl font-semibold">{activeSurface.label}</p>
					<p class="max-w-xl text-sm text-zinc-400">{activeSurface.description}</p>
					<p class="font-mono text-xs text-zinc-500">
						{activeSurface.origin}{activeSurface.healthPath ?? "/"} —
						{statusText(health.get(activeSurface.id) ?? UNKNOWN_HEALTH)}
					</p>
					<button
						class="rounded border border-zinc-700 px-3 py-1.5 text-sm hover:bg-zinc-800"
						onclick={() => openExternal(activeSurface)}>open in new tab ↗</button
					>
				</div>
			{:else}
				<iframe
					src={`${activeSurface.origin}${activeSurface.pagePath ?? "/"}`}
					title={activeSurface.label}
					class="h-full w-full border-0 bg-white"
				></iframe>
			{/if}
		{/if}
	</main>
</div>

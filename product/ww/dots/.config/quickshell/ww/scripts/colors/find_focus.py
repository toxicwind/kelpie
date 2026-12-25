import sys
import cv2
import numpy as np

def find_focus(image_path, target_aspect=9/16):
    img = cv2.imread(image_path)
    if img is None:
        return 0.5
    
    h, w, _ = img.shape
    # Resize to a standard width for speed
    scale = 400.0 / w
    small = cv2.resize(img, (400, int(h * scale)))
    sh, sw, _ = small.shape
    
    # 1. Edge map (Canny)
    gray = cv2.cvtColor(small, cv2.COLOR_BGR2GRAY)
    edges = cv2.Canny(gray, 50, 150)
    
    # 2. Saturation map
    hsv = cv2.cvtColor(small, cv2.COLOR_BGR2HSV)
    sat = hsv[:, :, 1]
    
    # 3. Skin/fur tone map (warm colors common in characters)
    hue = hsv[:, :, 0]
    skin_mask = (hue >= 0) & (hue <= 20) & (sat >= 20) & (sat <= 150)
    skin = skin_mask.astype(np.float32) * 100.0
    
    # 4. Combine them
    saliency = edges.astype(np.float32) + sat.astype(np.float32) + skin
    
    # 5. Vertical projection
    proj = np.sum(saliency, axis=0)
    
    # 6. Smooth the projection using a moving average
    window_size = int(sw * 0.05) or 1
    proj_smoothed = np.convolve(proj, np.ones(window_size)/window_size, mode='same')
    
    # 7. Find the best horizontal slice of the target aspect ratio
    # target width on the scaled image
    target_sw = int(sh * target_aspect)
    
    if target_sw >= sw:
        # Image is too narrow, focus is center
        return 0.5
        
    best_x = 0
    max_sum = -1
    for x in range(sw - target_sw + 1):
        s = np.sum(proj_smoothed[x : x + target_sw])
        if s > max_sum:
            max_sum = s
            best_x = x
            
    # Center of the best window
    center_x = best_x + target_sw / 2.0
    focus_fraction = center_x / sw
    return focus_fraction

if __name__ == "__main__":
    if len(sys.argv) > 1:
        path = sys.argv[1]
        aspect = float(sys.argv[2]) if len(sys.argv) > 2 else 9/16
        print(find_focus(path, aspect))
    else:
        print(0.5)

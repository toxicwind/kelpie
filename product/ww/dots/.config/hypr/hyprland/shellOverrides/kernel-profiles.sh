#!/usr/bin/env bash
# kernel-profiles.sh - Hyprland shell override for limine kernel profile management
# 
# This script provides:
# - Profile switching via hotkey
# - Profile status monitoring
# - Profile editing interface
# - Integration with Hyprland settings

set -euo pipefail

# ============================================================================
# Configuration
# ============================================================================

<<<<<<< HEAD
KERNEL_PROFILES_DIR="/home/toxic/pens/kelpie/products/ww/system-tuning/limine/kernel-profiles/profiles"
GLOBAL_CONF="/home/toxic/pens/kelpie/products/ww/system-tuning/limine/kernel-profiles/global.conf"
RENDER_SCRIPT="/home/toxic/pens/kelpie/products/ww/system-tuning/limine/kernel-profiles/render.sh"
DETECT_SCRIPT="/home/toxic/pens/kelpie/products/ww/system-tuning/limine/kernel-profiles/detect.sh"
=======
KERNEL_PROFILES_DIR="/home/toxic/pens/pens/kelpie/products/ww/system-tuning/limine/kernel-profiles/profiles"
GLOBAL_CONF="/home/toxic/pens/pens/kelpie/products/ww/system-tuning/limine/kernel-profiles/global.conf"
RENDER_SCRIPT="/home/toxic/pens/pens/kelpie/products/ww/system-tuning/limine/kernel-profiles/render.sh"
DETECT_SCRIPT="/home/toxic/pens/pens/kelpie/products/ww/system-tuning/limine/kernel-profiles/detect.sh"
>>>>>>> origin/main

# Current profile
CURRENT_PROFILE=""

# ============================================================================
# Profile Management Functions
# ============================================================================

# Get all available profiles
get_profiles() {
  local profiles=()
  
  if [[ -d "${KERNEL_PROFILES_DIR}" ]]; then
    profiles=("$(ls -1 "${KERNEL_PROFILES_DIR}"/*.profile 2>/dev/null | xargs -n1 basename | sed 's/\.profile$//')")
  fi
  
  printf '%s\n' "${profiles[@]}"
}

# Get currently active profile
get_active_profile() {
  if [[ -f "${GLOBAL_CONF}" ]]; then
    local default_entry
    default_entry=$(grep -oP 'DEFAULT_ENTRY\s*=\s*"\K[^"]+' "${GLOBAL_CONF}" 2>/dev/null || echo "")
    echo "${default_entry:-'unknown'}"
  else
    echo "unknown"
  fi
}

# Get profile details
get_profile_details() {
  local profile_name="$1"
  local profile_path="${KERNEL_PROFILES_DIR}/${profile_name}.profile"
  
  if [[ ! -f "${profile_path}" ]]; then
    echo "Profile not found: ${profile_path}"
    return 1
  fi
  
  # Parse profile structure
  local kernel cmdline module_path
  kernel=$(grep -oP 'kernel_path\s*=\s*"\K[^"]+' "${profile_path}" 2>/dev/null || echo "")
  cmdline=$(grep -oP 'cmdline\s*=\s*"\K[^"]+' "${profile_path}" 2>/dev/null || echo "")
  module_path=$(grep -oP 'module_path\s*=\s*"\K[^"]+' "${profile_path}" 2>/dev/null || echo "")
  
  echo "Name: ${profile_name}"
  echo "Kernel: ${kernel}"
  echo "Cmdline: ${cmdline}"
  echo "Module Path: ${module_path}"
}

# ============================================================================
# Profile Switching
# ============================================================================

# Switch to a specific profile
switch_profile() {
  local profile_name="$1"
  
  if [[ -z "$profile_name" ]]; then
    echo "[kernel-profiles] Usage: switch_profile <profile_name>"
    return 1
  fi
  
  # Validate profile exists
  local profile_path="${KERNEL_PROFILES_DIR}/${profile_name}.profile"
  if [[ ! -f "${profile_path}" ]]; then
    echo "[kernel-profiles] Profile '${profile_name}' not found"
    return 1
  fi
  
  # Update global.conf
  sed -i "s|^DEFAULT_ENTRY=.*|DEFAULT_ENTRY=\"${profile_name}\"|" "${GLOBAL_CONF}"
  
  # Render new limine.conf
  bash "${RENDER_SCRIPT}" --profile "${profile_name}"
  
  echo "[kernel-profiles] Switched to profile: ${profile_name}"
  
  # Notify Hyprland
  hyprctl dispatch exec -- "echo 'Kernel profile changed to ${profile_name}'"
}

# Cycle through profiles
cycle_profiles() {
  local profiles=($(get_profiles))
  local current_index=0
  
  # Find current profile index
  for i in "${!profiles[@]}"; do
    if [[ "${profiles[$i]}" == "${CURRENT_PROFILE}" ]]; then
      current_index=$i
      break
    fi
  done
  
  # Calculate next profile
  local next_index=$(( (current_index + 1) % ${#profiles[@]} ))
  local next_profile="${profiles[$next_index]}"
  
  switch_profile "$next_profile"
}

# ============================================================================
# Profile Status Monitoring
# ============================================================================

# Monitor profile status
monitor_profile() {
  local current_kernel
  current_kernel=$(detect_current_kernel 2>/dev/null || echo "unknown")
  local current_profile
  current_profile=$(detect_current_profile 2>/dev/null || echo "unknown")
  
  echo "[kernel-profiles] Current: ${current_profile} | Kernel: ${current_kernel}"
  
  # Update Hyprland status bar
  hyprctl dispatch exec -- "echo 'Kernel: ${current_profile}'"
}

# ============================================================================
# Profile Editing
# ============================================================================

# Edit a profile
edit_profile() {
  local profile_name="$1"
  
  if [[ -z "$profile_name" ]]; then
    echo "[kernel-profiles] Usage: edit_profile <profile_name>"
    return 1
  fi
  
  local profile_path="${KERNEL_PROFILES_DIR}/${profile_name}.profile"
  
  # Open in default editor
  hyprctl dispatch exec -- "nano ${profile_path}"
}

# ============================================================================
# Main CLI
# ============================================================================

main() {
  local command="${1:-help}"
  shift || true
  
  case "$command" in
    switch)
      switch_profile "$@"
      ;;
    cycle)
      cycle_profiles
      ;;
    monitor)
      monitor_profile
      ;;
    edit)
      edit_profile "$@"
      ;;
    status)
      echo "Current Profile: $(get_active_profile)"
      echo "Available Profiles: $(get_profiles | tr '\n' ' ')"
      ;;
    help|--help|-h)
      echo "kernel-profiles.sh - Hyprland shell override for kernel profile management"
      echo ""
      echo "Usage: kernel-profiles.sh <command> [args...]"
      echo ""
      echo "Commands:"
      echo "  switch <profile>    Switch to a specific profile"
      echo "  cycle               Cycle through profiles"
      echo "  monitor             Monitor profile status"
      echo "  edit <profile>      Edit a profile file"
      echo "  status              Show current profile and available profiles"
      echo "  help                Show this help message"
      ;;
    *)
      echo "Unknown command: $command"
      echo "Run 'kernel-profiles.sh help' for usage information."
      exit 1
      ;;
  esac
}

main "$@"

#!/usr/bin/env bash
# Quick launcher for the maximal Pens-scripts stack (uses pypr / Hyprspace friendly)
case "$1" in
  openfang) xdg-open http://127.0.0.1:4200 ;;
  vllm) xdg-open http://127.0.0.1:8000/v1 ;;
  *) ~/Pens-scripts-maximal/bin/Pens-scripts-maximal.sh full ;;
esac

#!/usr/bin/env bash
# Quick launcher for the maximal sovereign stack (uses pypr / Hyprspace friendly)
case "$1" in
  openfang) xdg-open http://127.0.0.1:4200 ;;
  vllm) xdg-open http://127.0.0.1:8000/v1 ;;
  *) /home/toxic/pens/Pens-maximal/bin/sovereign-maximal.sh full ;;
esac

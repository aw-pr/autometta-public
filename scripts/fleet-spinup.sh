#!/usr/bin/env bash
exec python3 "$(dirname "${BASH_SOURCE[0]}")/lib/fleet_spinup.py" "$@"

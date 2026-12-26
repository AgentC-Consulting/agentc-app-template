#!/bin/sh
set -eu
cd "$(dirname "$0")"
: "${DATABASE_URL:?Set DATABASE_URL before running production migrations}"
export AMBER_ENV=production APP_ENV=production
exec ./bin/migrate up

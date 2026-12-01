#!/usr/bin/env bash
# Rebuild site/stack.tar.gz from site/files and stamp today's date into the page footer.
# Run it before each deploy.
set -euo pipefail
export LC_TIME=C
cd "$(dirname "$0")/site"
tar --transform 's,^files,stack,' --sort=name --owner=0 --group=0 -czf stack.tar.gz files
echo "built site/stack.tar.gz"
sed -i -E "s|<time datetime=\"[0-9-]+\">[^<]*</time>|<time datetime=\"$(date +%F)\">$(date '+%-d %B %Y')</time>|" index.html
grep -q "<time datetime=\"$(date +%F)\">" index.html || { echo "build.sh: footer date not stamped" >&2; exit 1; }
echo "stamped footer: $(date '+%-d %B %Y')"

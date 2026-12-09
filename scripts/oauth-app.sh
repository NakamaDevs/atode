#!/bin/sh
set -eu

if [ "$#" -ne 1 ]; then
    printf 'Usage: mise run oauth:app -- <name>\n' >&2
    exit 2
fi

script_dir=$(CDPATH='' cd "$(dirname "$0")" && pwd)
form_url=https://github.com/organizations/NakamaDevs/settings/applications/new

python3 - "$script_dir/../deploy/oauth-apps.toml" "$1" <<'PY'
import sys
import tomllib

values_path, name = sys.argv[1:]
with open(values_path, "rb") as values:
    apps = tomllib.load(values)

if name not in apps:
    sys.exit(f"Unknown OAuth app {name!r}. Available names: {', '.join(apps)}")

app = apps[name]
print(f"Application name: {app['application_name']}")
print(f"Homepage URL: {app['homepage_url']}")
print(f"Application description: {app['description']}")
print(f"Authorization callback URL: {app['callback_url']}")
for extra in app.get("extra_callback_urls", []):
    print(f"Extra callback URL (add after you create the app): {extra}")
print("Enable Device Flow:", "checked" if app["device_flow"] else "unchecked")
PY
printf 'Form: %s\n' "$form_url"

case "$(uname -s)" in
    Darwin) exec open "$form_url" ;;
    Linux) exec xdg-open "$form_url" ;;
    *)
        printf 'Open the form URL in your browser.\n' >&2
        exit 1
        ;;
esac

#!/bin/bash
set -eu
mkdir -p build/cache
export MOCK_BIN=$(mktemp -d "$PWD/build/tests.XXXXXX")
cat > "$MOCK_BIN/adb" <<'MOCK'
#!/bin/bash
echo "$# $*" >> "$MOCK_BIN/log"
mode=$(cat "$MOCK_BIN/mode")
if [ "$1" = devices ]; then
 echo "dev device model:Test"
 if [ "$mode" = multi ]; then echo "other device model:Test2"; fi
elif [ "$mode" = fail ]; then echo "Failure [INSTALL_FAILED_INSUFFICIENT_STORAGE]"; exit 1
elif [[ "$*" == *resolve-activity* ]]; then echo com.example.game/.LauncherActivity
elif [[ "$*" == *"am start"* ]]; then echo "Status: ok"
else echo Success; fi
MOCK
echo '#!/bin/bash
echo "package: name='\''com.example.game'\''"' > "$MOCK_BIN/aapt"
chmod +x "$MOCK_BIN/adb" "$MOCK_BIN/aapt"
swiftc -DTESTING -module-cache-path build/cache Core.swift Model.swift Tests/main.swift -o "$MOCK_BIN/test"
"$MOCK_BIN/test"

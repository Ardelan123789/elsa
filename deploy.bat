@echo off
SET PATH=C:\Program Files\nodejs;C:\Users\ardel\AppData\Roaming\npm;%PATH%
cd /d "%~dp0"
echo Deploying Firebase Cloud Functions...
"C:\Program Files\nodejs\node.exe" "C:\Users\ardel\AppData\Roaming\npm\node_modules\firebase-tools\lib\bin\firebase.js" deploy --only functions
pause

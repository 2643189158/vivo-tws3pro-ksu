$ErrorActionPreference='Stop'
Set-Location $PSScriptRoot
$base="$HOME\Doubao\chats\2026-10-11\new-chat\android-build-env"
$env:JAVA_HOME="$base\jdk-17.0.20.1+1"
$bt="$base\android-sdk\build-tools\36.0.0"
$jar="$base\android-sdk\platforms\android-37.0\android.jar"
New-Item -ItemType Directory -Force route-classes,route-dex | Out-Null
& "$env:JAVA_HOME\bin\javac.exe" -encoding UTF-8 --release 11 -cp "$jar;api.jar" -d route-classes java/org/local/vivotws/ksu/HookRuntime.java java/org/local/vivotws/ksu/AudioRoute.java java/org/local/vivotws/ksu/LeReconnect.java java/org/local/vivotws/ksu/VolumeSync.java java/org/local/vivotws/ksu/LeDiscovery.java java/org/local/vivotws/ksu/PolicyKeeper.java java/org/local/vivotws/ksu/LeaGuard.java
if($LASTEXITCODE){throw 'javac'}
& "$bt\d8.bat" --lib $jar --min-api 31 --output route-dex api.jar (Get-ChildItem route-classes -Recurse -Filter *.class).FullName
if($LASTEXITCODE){throw 'd8'}


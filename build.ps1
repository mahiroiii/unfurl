# Builds dist\Unfurl.apk: the reading pages (web\), then the app around them.
#   -DebugBuild     builds dist\Unfurl-debug.apk instead, whose pages can be
#                   inspected at chrome://inspect.
#   $env:KOODO_DIR  where the Koodo Reader files come from (default: koodo\ in
#                   this project; a full Koodo Reader checkout also works).
#                   See NOTICE.md.
# build.sh does the same on Linux and macOS.
param([switch]$DebugBuild)
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot

# Tools that are not set up in the environment are looked for in the root of
# this drive and of drive D.
foreach ($root in (Split-Path $PSScriptRoot -Qualifier), 'D:') {
    if (-not $env:JAVA_HOME -and (Test-Path "$root\jdk-21")) { $env:JAVA_HOME = "$root\jdk-21" }
    if (-not $env:ANDROID_HOME -and (Test-Path "$root\android-sdk")) {
        $env:ANDROID_HOME = "$root\android-sdk"
        if (-not $env:GRADLE_USER_HOME) { $env:GRADLE_USER_HOME = "$root\android-sdk\.gradle" }
    }
    if (-not (Get-Command flutter -ErrorAction Ignore) -and (Test-Path "$root\flutter\bin")) {
        $env:PATH = "$root\flutter\bin;$env:PATH"
        if (-not $env:PUB_CACHE) { $env:PUB_CACHE = "$root\flutter\.pub-cache" }
    }
}
if ($env:JAVA_HOME) { $env:PATH = "$env:JAVA_HOME\bin;$env:PATH" }
foreach ($tool in 'node', 'npm', 'flutter', 'java', 'keytool') {
    if (-not (Get-Command $tool -ErrorAction Ignore)) { throw "Missing tool: $tool" }
}

function Invoke-Step([scriptblock]$Step) {
    & $Step
    if ($LASTEXITCODE) { throw "Failed: $Step" }
}

Push-Location web
try {
    $installed = Get-Item node_modules\.package-lock.json -Force -ErrorAction Ignore
    if (-not $installed -or (Get-Item package-lock.json).LastWriteTime -gt $installed.LastWriteTime) {
        Invoke-Step { npm ci --no-fund --no-audit }
    }
    Invoke-Step { npm run build }
} finally { Pop-Location }
New-Item -ItemType Directory -Force dist | Out-Null

if ($DebugBuild) {
    Invoke-Step { flutter build apk --debug }
    Copy-Item build\app\outputs\flutter-apk\app-debug.apk dist\Unfurl-debug.apk -Force
    Write-Host 'Built dist\Unfurl-debug.apk'
    return
}

# One signing key for good: Android only installs an update over an app that
# was signed with the same one.
$signing = Join-Path $HOME '.local\share\unfurl\signing'
$store = Join-Path $signing 'reader.p12'
$passwordFile = Join-Path $signing 'password'
if (-not (Test-Path $store)) {
    Write-Host "No signing key in $signing, making a new one."
    New-Item -ItemType Directory -Force $signing | Out-Null
    $random = & node -e 'process.stdout.write(crypto.randomBytes(32).toString(`hex`))'
    [IO.File]::WriteAllText($passwordFile, $random)
    Invoke-Step {
        keytool -genkeypair -noprompt -storetype PKCS12 -keystore $store `
            -storepass:file $passwordFile -alias reader -keyalg RSA -keysize 3072 `
            -validity 10000 -dname 'CN=Unfurl (Local Build)'
    }
}

# Gradle reads the key from a file that is there only while it builds.
$keyFile = Join-Path $PSScriptRoot 'android\key.properties'
try {
    $password = [IO.File]::ReadAllText($passwordFile).Trim()
    [IO.File]::WriteAllLines($keyFile, [string[]]@(
            "storeFile=$($store.Replace('\', '/'))",
            "storePassword=$password",
            'keyAlias=reader',
            "keyPassword=$password"
        ))
    Invoke-Step { flutter build apk --release --target-platform android-arm,android-arm64 }
} finally { Remove-Item $keyFile -Force -ErrorAction Ignore }
Copy-Item build\app\outputs\flutter-apk\app-release.apk dist\Unfurl.apk -Force
Write-Host 'Built dist\Unfurl.apk'

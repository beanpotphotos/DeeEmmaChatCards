$ErrorActionPreference = "Stop"

$Root = $PSScriptRoot
$TestScript = Join-Path $Root "tests\test_ecc.py"
$LocalDist = Join-Path $Root "dist\DeeEmmaChatCards.ext"

# Locate Python (preferring local FG-MCP-Server venv if present, otherwise PATH)
$VenvPy = Join-Path $env:APPDATA "SmiteWorks\Fantasy Grounds\FG-MCP-Server\.venv\Scripts\python.exe"
if (Test-Path $VenvPy) {
    $Py = $VenvPy
} elseif (Get-Command python -ErrorAction SilentlyContinue) {
    $Py = (Get-Command python).Source
} elseif (Get-Command py -ErrorAction SilentlyContinue) {
    $Py = (Get-Command py).Source
} else {
    throw "Python 3 not found. Install Python 3 (with 'lupa' for tests) and ensure it is on PATH."
}

Write-Host "Running DeeEmmaChatCards verification suite..."
& $Py $TestScript | Select-Object -Last 8
if ($LASTEXITCODE -ne 0) {
    throw "Verification failed (exit code $LASTEXITCODE). Aborting build."
}

New-Item -ItemType Directory -Force (Split-Path $LocalDist) | Out-Null

@"
import os, zipfile

root_dir = r'''$Root'''
out_zip = r'''$LocalDist'''
exclude_dirs = {'tests', 'dist', 'screenshots', '.git', '__pycache__', '.vscode'}
allowed_exts = {'.xml', '.lua', '.png', '.jpg', '.jpeg', '.webp', '.ttf', '.fgf'}

count = 0
with zipfile.ZipFile(out_zip, 'w', zipfile.ZIP_DEFLATED) as z:
    for cur, dirs, files in os.walk(root_dir):
        dirs[:] = sorted(d for d in dirs if d not in exclude_dirs)
        for f in sorted(files):
            ext = os.path.splitext(f)[1].lower()
            if ext not in allowed_exts:
                continue
            full = os.path.join(cur, f)
            rel = os.path.relpath(full, root_dir).replace(os.sep, '/')
            z.write(full, rel)
            count += 1

print(f"Packaged {out_zip} ({count} files, {os.path.getsize(out_zip)/1024:.1f} KB)")
"@ | & $Py -

if ($LASTEXITCODE -ne 0) {
    throw "Packaging failed."
}

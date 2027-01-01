# Builds the website and publishes it at aiv-dev.com.
#
#   https://aiv-dev.com/kitvei-harayah/       the project's home page (site/index.template.html)
#   https://aiv-dev.com/kitvei-harayah/app/   the web version of the app
#
# Everything is stored in <User>/<Repo>: the code, the releases, and the built site
# (branch "website"). <SiteOwner>/<Repo> holds no copy: its "site" folder is a submodule
# that points to a commit of that branch, and its workflow shows it at aiv-dev.com/<repo>/.
# The branch "gh-pages" of <User>/<Repo> only holds the site-moved page (site/moved.html).
#
# Usage (PowerShell, from this folder):
#   powershell -ExecutionPolicy Bypass -File deploy_github_pages.ps1 -User AshiVered -Repo kitvei-harayah -DirectDownload
#
# Git asks for your GitHub sign-in the first time.
param(
    [Parameter(Mandatory = $true)][string]$User,   # owner of the code, the releases and the built site
    [Parameter(Mandatory = $true)][string]$Repo,
    [string]$SiteOwner = "AIV-DEV",   # owner of the repository that shows the site (submodule only)
    [switch]$SkipBuild,       # reuse an existing build\web (already built with -BaseHref /<repo>/app/)
    [switch]$DirectDownload,  # link the download button straight to the release zip (once attached)
    [string]$DownloadVersion = ""   # release to link to, if newer than the latest attached one
)

$ErrorActionPreference = "Stop"
$proj = Split-Path -Parent $MyInvocation.MyCommand.Path

# 1. the web app, served from /<repo>/app/
if (-not $SkipBuild) {
    powershell -ExecutionPolicy Bypass -File (Join-Path $proj "build.ps1") web -BaseHref "/$Repo/app/"
    if ($LASTEXITCODE -ne 0) { throw "Web build failed" }
}

# 2. the home page, with the app inside it
$site = Join-Path $proj "build\site"
if (Test-Path $site) { Remove-Item -Recurse -Force $site }
$siteArgs = @("--user", $User, "--repo", $Repo, "--out", $site)
if ($DirectDownload) { $siteArgs += "--direct-download" }
if ($DownloadVersion -ne "") { $siteArgs += @("--download-version", $DownloadVersion) }
python (Join-Path $proj "tools\build_site.py") @siteArgs
if ($LASTEXITCODE -ne 0) { throw "Site build failed" }
New-Item -ItemType Directory -Force (Join-Path $site "app") | Out-Null
Copy-Item (Join-Path $proj "build\web\*") (Join-Path $site "app") -Recurse -Force

# 3. commit and push as the "website" branch
Push-Location $site
try {
    git init -q
    git checkout -q -b website
    git add -A
    git commit -q -m "Publish website"
    git remote add origin "https://github.com/$User/$Repo.git"
    git push -f origin website
    if ($LASTEXITCODE -ne 0) { throw "git push failed" }
    $commit = git rev-parse HEAD
}
finally {
    Pop-Location
}

# 4. point the submodule of the showing repository to the new commit; its workflow publishes it
$view = Join-Path $proj "build\site-view"
if (Test-Path $view) { Remove-Item -Recurse -Force $view }
git clone -q --depth 1 "https://github.com/$SiteOwner/$Repo.git" $view
if ($LASTEXITCODE -ne 0) { throw "git clone of $SiteOwner/$Repo failed" }
Push-Location $view
try {
    git update-index --cacheinfo "160000,$commit,site"
    git commit -q -m "Update the site"
    git push origin main
    if ($LASTEXITCODE -ne 0) { throw "git push to $SiteOwner/$Repo failed" }
}
finally {
    Pop-Location
}
Write-Host ""
Write-Host "Site: https://aiv-dev.com/$Repo/   (updates within a few minutes)"

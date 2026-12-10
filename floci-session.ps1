# floci-session.ps1  (IT237 Cloud and DevOps Fundamentals)
#
# WHAT THIS DOES
# Floci is a free program that pretends to be AWS on your own laptop. It runs
# in Docker and listens at http://localhost:4566. This script gets this
# PowerShell window ready to use it:
#   1. checks that Docker Desktop is running
#   2. starts the Floci container (or creates it the first time)
#   3. points the AWS CLI (the "aws" command) at Floci instead of real AWS
#
# HOW TO RUN IT (every time you open a new PowerShell window)
#   . .\floci-session.ps1        <- note the dot and space at the start
# The dot keeps the settings in THIS window. Without it they disappear.
#
# These settings only last until you close the window. When you are done,
# type  floci-off  to point the "aws" command back at real AWS.

$FlociName  = "floci"
$FlociImage = "floci/floci:latest"
$FlociUrl   = "http://localhost:4566"

function Write-Step($text) { Write-Host "==> $text" -ForegroundColor Cyan }

# --- 1. Is the AWS CLI installed? -------------------------------------------
# Right after installing, an old PowerShell window may not know where aws.exe is.
if (-not (Get-Command aws -ErrorAction SilentlyContinue)) {
    $awsFolder = "C:\Program Files\Amazon\AWSCLIV2"
    if (Test-Path "$awsFolder\aws.exe") {
        $env:Path = "$env:Path;$awsFolder"
    } else {
        Write-Host "The AWS CLI is not installed. Install it first (see the setup guide)." -ForegroundColor Red
        return
    }
}

# --- 2. Is Docker Desktop running? ------------------------------------------
Write-Step "Checking Docker Desktop"
docker info --format "{{.ServerVersion}}" 2>$null | Out-Null
if ($LASTEXITCODE -ne 0) {
    Write-Host "Docker Desktop is not running. Open Docker Desktop, wait until it says" -ForegroundColor Red
    Write-Host "'Engine running' (bottom left), then run this script again." -ForegroundColor Red
    return
}

# --- 3. Start Floci ------------------------------------------------------------
Write-Step "Starting Floci"
$state = docker inspect -f "{{.State.Status}}" $FlociName 2>$null
if ($LASTEXITCODE -eq 0) {
    # An older Floci container that keeps everything in memory loses your
    # buckets when it restarts. Replace it once with one that saves to disk.
    $envs = docker inspect -f "{{json .Config.Env}}" $FlociName
    if ($envs -notmatch "FLOCI_STORAGE_MODE=hybrid") {
        Write-Host "    Replacing an older Floci that forgot everything on restart (one time only)."
        Write-Host "    Anything you made before is gone; start Part 3 again from step 1." -ForegroundColor Yellow
        docker rm -f $FlociName | Out-Null
        $state = $null
    }
}
if (-not $state) {
    # First time: download the image (about 370 MB) and create the container.
    #  -p 4566:4566        open port 4566 on your laptop
    #  -e FLOCI_STORAGE_MODE=hybrid  save your buckets and files to disk...
    #  -v floci-data:/app/data       ...in a Docker volume named floci-data,
    #                                so they survive a restart or reboot
    #  -v ...docker.sock   lets Floci start containers for EC2, Lambda and RDS
    #  --restart unless-stopped   start again automatically with Docker Desktop
    docker run -d --name $FlociName -p 4566:4566 `
        -e FLOCI_STORAGE_MODE=hybrid -e FLOCI_STORAGE_PERSISTENT_PATH=/app/data `
        -v floci-data:/app/data `
        -v //var/run/docker.sock:/var/run/docker.sock -u root `
        --restart unless-stopped $FlociImage | Out-Null
} elseif ($state -ne "running") {
    docker start $FlociName | Out-Null
}

# Wait until Floci answers (usually a second or two).
$ready = $false
for ($i = 0; $i -lt 30; $i++) {
    try {
        Invoke-WebRequest "$FlociUrl/_floci/health" -UseBasicParsing -TimeoutSec 2 | Out-Null
        $ready = $true; break
    } catch { Start-Sleep 1 }
}
if (-not $ready) {
    Write-Host "Floci did not answer at $FlociUrl. Try: docker logs floci" -ForegroundColor Red
    return
}

# --- 4. Point the AWS CLI at Floci ---------------------------------------------
# These are the same settings the AWS CLI uses for real AWS. Floci accepts any
# key, so "test" is fine. NEVER put a real AWS key here.
Write-Step "Pointing the AWS CLI at Floci"
$env:AWS_ENDPOINT_URL      = $FlociUrl     # send every aws command to Floci
$env:AWS_ACCESS_KEY_ID     = "test"        # fake key (Floci accepts anything)
$env:AWS_SECRET_ACCESS_KEY = "test"
$env:AWS_DEFAULT_REGION    = "us-east-1"   # US East (N. Virginia)
$env:AWS_PAGER             = ""            # print results instead of opening a pager

# floci-off: go back to normal (real AWS) in this window.
function global:floci-off {
    Remove-Item Env:AWS_ENDPOINT_URL, Env:AWS_ACCESS_KEY_ID, Env:AWS_SECRET_ACCESS_KEY, Env:AWS_DEFAULT_REGION -ErrorAction SilentlyContinue
    Write-Host "The aws command now points at real AWS again (Floci keeps running in Docker)."
}

Write-Host ""
Write-Host "Ready! This window now talks to Floci (your local AWS)." -ForegroundColor Green
Write-Host "  Try:          aws s3 ls"
Write-Host "  Web console:  $FlociUrl/_floci/ui"
Write-Host "  When done:    floci-off"

# deploy.ps1: puts the site folder in the store-site bucket in Floci, in one command.
# Run it from the project-store folder, after  . ..\floci-session.ps1
#   .\deploy.ps1

$Bucket = "store-site"

# 1. Work out which version this is from Git, for example v1.0.
#    --tags   use your tags (v1.0, v1.1, ...)
#    --always if there is no tag yet, use the commit's short ID instead
#    --dirty  add "-dirty" if you changed files but did not commit them
$version = git describe --tags --always --dirty
if (-not $version) {
    Write-Host "This folder is not a Git repo. cd to project-store first." -ForegroundColor Red
    return
}

# 2. Write the version into the site, so anyone can open /version.txt and see what is live.
Set-Content -Path site\version.txt -Value $version -Encoding ascii

# 3. Upload. "sync" only sends files that are new or changed (faster than "cp --recursive"),
#    and --delete removes files from the bucket that are no longer in the site folder.
aws s3 sync site "s3://$Bucket" --delete
if ($LASTEXITCODE -ne 0) {
    Write-Host "Upload failed. Is Floci running? Run  . ..\floci-session.ps1  first." -ForegroundColor Red
    return
}

Write-Host ""
Write-Host "Deployed $version" -ForegroundColor Green
Write-Host "  Site:    http://$Bucket.s3-website-us-east-1.localhost:4566/"
Write-Host "  Version: http://$Bucket.s3-website-us-east-1.localhost:4566/version.txt"

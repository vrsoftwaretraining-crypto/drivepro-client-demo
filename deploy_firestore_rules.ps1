$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
firebase use drivingschool-3fc49
firebase deploy --only firestore:rules
Write-Host "Firestore rules deployed. Build a fresh production APK before testing." -ForegroundColor Green

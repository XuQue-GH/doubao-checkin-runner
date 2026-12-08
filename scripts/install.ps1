$ErrorActionPreference = 'Continue'
Write-Host "whoami: $(whoami)"
whoami /groups | Select-String -Pattern 'Mandatory Label' | ForEach-Object { Write-Host $_ }
$url = $env:INSTALLER_URL
$out = Join-Path $env:RUNNER_TEMP 'Doubao-Setup.exe'
Write-Host "downloading $url"
Invoke-WebRequest -Uri $url -OutFile $out -UseBasicParsing
Write-Host "size: $((Get-Item $out).Length)"
Start-Process -FilePath $out -ArgumentList '/S'
Start-Sleep -Seconds 12
Get-Process | Where-Object { $_.ProcessName -match 'Doubao|setup|Saman' } | Select-Object ProcessName,Id,MainWindowTitle | Format-Table | Out-String | Write-Host

$out = schtasks.exe /query /tn "FkaceElevated" /v /fo LIST 2>&1
$out | Out-String -Width 200

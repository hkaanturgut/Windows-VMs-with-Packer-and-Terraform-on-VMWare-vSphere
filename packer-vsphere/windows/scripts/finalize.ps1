# Runs as Packer's shutdown command. Shutdown is queued first because the
# WinRM changes below can drop Packer's own connection.
shutdown.exe /s /t 30 /f

# Undo the insecure WinRM settings that were only needed for the build.
Set-Item WSMan:\localhost\Client\Auth\Basic -Value $false -Force
Set-Item WSMan:\localhost\Service\Auth\Basic -Value $false -Force
Set-Item WSMan:\localhost\Service\AllowUnencrypted -Value $false -Force

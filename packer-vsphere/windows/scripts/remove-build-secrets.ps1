# The answer file and autologon settings hold the build password in plain text.
$ErrorActionPreference = 'Stop'
$files = @(
    'C:\Windows\Panther\unattend.xml'
    'C:\Windows\Panther\Unattend\unattend.xml'
    'C:\Windows\System32\Sysprep\unattend.xml'
    'C:\Windows\System32\Sysprep\Panther\unattend.xml'
)
foreach ($file in $files) {
    if (Test-Path $file) { Remove-Item -Path $file -Force }
}

$winlogon = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon'
Set-ItemProperty $winlogon -Name AutoAdminLogon -Value '0'
Remove-ItemProperty $winlogon -Name DefaultPassword, AutoLogonCount -ErrorAction SilentlyContinue

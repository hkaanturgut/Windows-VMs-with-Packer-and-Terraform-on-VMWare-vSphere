@echo off
rem Find the VMware Tools ISO on whichever drive letter it was given.
for %%d in (D E F G H) do if exist "%%d:\Program Files\VMware\VMware Tools\" (
  start /wait "" %%d:\setup64.exe /s /v "/qn REBOOT=R"
  exit /b
)
echo VMware Tools ISO not found
exit /b 1

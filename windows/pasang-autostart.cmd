@echo off
rem Membuat shortcut di folder Startup supaya Chat Toko jalan saat login Windows.
rem Membatalkan: Win+R, ketik shell:startup, hapus "Chat Toko".
set "APP=%~dp0ChatTokoWeb.exe"
if not exist "%APP%" (
  echo ChatTokoWeb.exe belum ada. Jalankan build.cmd dulu.
  exit /b 1
)
powershell -NoProfile -Command "$ErrorActionPreference = 'Stop'; $l = Join-Path ([Environment]::GetFolderPath('Startup')) 'Chat Toko.lnk'; $w = New-Object -ComObject WScript.Shell; $s = $w.CreateShortcut($l); $s.TargetPath = $env:APP; $s.WorkingDirectory = Split-Path $env:APP; $s.Save(); 'Shortcut : ' + $l; 'Target   : ' + $w.CreateShortcut($l).TargetPath"

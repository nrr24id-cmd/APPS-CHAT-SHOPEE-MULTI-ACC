@echo off
rem Membangun ChatTokoWeb.exe dengan kompiler C# bawaan Windows. Butuh tiga DLL WebView2 di folder ini (lihat README).
"%WINDIR%\Microsoft.NET\Framework64\v4.0.30319\csc.exe" /nologo /target:winexe /platform:x64 /codepage:65001 /out:"%~dp0ChatTokoWeb.exe" /win32icon:"%~dp0ChatToko.ico" /resource:"%~dp0ChatToko.ico",ChatToko.ico /r:"%~dp0Microsoft.Web.WebView2.Core.dll" /r:"%~dp0Microsoft.Web.WebView2.WinForms.dll" /r:System.Windows.Forms.dll /r:System.Drawing.dll /r:System.Web.Extensions.dll "%~dp0ChatTokoWeb.cs"

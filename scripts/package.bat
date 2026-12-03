@echo off
REM Builds dist\ClassPulse-Lecturer.zip and dist\ClassPulse-Student.zip, which run on other laptops without building.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0package.ps1"

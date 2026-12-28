@echo off
rem Use this if the normal start shows a black screen or closes at once: it runs the game through OpenGL.
cd /d "%~dp0"
if not exist "FallowCounty.exe" (
  echo Please unzip the whole folder first, then run this file again.
  pause
  exit /b 1
)
start "" "FallowCounty.exe" --rendering-method gl_compatibility

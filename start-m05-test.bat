@echo off
setlocal
pushd "%~dp0" || exit /b 1
py -3 -c "import sys; sys.exit(sys.version_info < (3, 10))" >nul 2>&1
if not errorlevel 1 goto use_py
python tools/start_m05_test.py %*
set "RESULT=%ERRORLEVEL%"
goto finish
:use_py
py -3 tools/start_m05_test.py %*
set "RESULT=%ERRORLEVEL%"
:finish
popd
exit /b %RESULT%

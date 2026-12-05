@echo off
setlocal
pushd "%~dp0" || exit /b 1
py -3 -c "import sys; sys.exit(sys.version_info < (3, 10))" >nul 2>&1
if not errorlevel 1 goto use_py
python -c "import sys; sys.exit(sys.version_info < (3, 10))" >nul 2>&1
if not errorlevel 1 goto use_python
echo Python 3.10 or newer is required. Recommended: 3.12.
echo Install: winget install -e --id Python.Python.3.12
set "RESULT=1"
goto finish

:use_py
py -3 -m tools.import_data.setup %*
set "RESULT=%ERRORLEVEL%"
goto finish

:use_python
python -m tools.import_data.setup %*
set "RESULT=%ERRORLEVEL%"

:finish
popd
exit /b %RESULT%

$ErrorActionPreference = "Stop"

$mainPath = Join-Path $PWD "windows/runner/main.cpp"
if (-not (Test-Path $mainPath)) {
  throw "Flutter Windows runner main.cpp was not generated."
}

$source = Get-Content $mainPath -Raw
if ($source.Contains("AttachMidnightRavenToDesktop")) {
  Write-Host "Desktop wallpaper integration is already installed."
  exit 0
}

$helper = @'
#include <windows.h>

static BOOL CALLBACK FindRavenWorkerW(HWND top, LPARAM result) {
  HWND shellView = FindWindowExW(top, nullptr, L"SHELLDLL_DefView", nullptr);
  if (shellView != nullptr) {
    HWND worker = FindWindowExW(nullptr, top, L"WorkerW", nullptr);
    if (worker != nullptr) {
      *reinterpret_cast<HWND*>(result) = worker;
      return FALSE;
    }
  }
  return TRUE;
}

static void AttachMidnightRavenToDesktop(HWND window) {
  HWND progman = FindWindowW(L"Progman", nullptr);
  DWORD_PTR messageResult = 0;
  if (progman != nullptr) {
    SendMessageTimeoutW(progman, 0x052C, 0, 0, SMTO_NORMAL, 1000, &messageResult);
  }

  HWND worker = nullptr;
  EnumWindows(FindRavenWorkerW, reinterpret_cast<LPARAM>(&worker));
  if (worker == nullptr) {
    worker = progman;
  }
  if (worker == nullptr || window == nullptr) {
    return;
  }

  SetParent(window, worker);
  LONG_PTR style = GetWindowLongPtrW(window, GWL_STYLE);
  style &= ~(WS_CAPTION | WS_THICKFRAME | WS_MINIMIZEBOX | WS_MAXIMIZEBOX |
             WS_SYSMENU | WS_POPUP);
  style |= WS_CHILD | WS_VISIBLE;
  SetWindowLongPtrW(window, GWL_STYLE, style);

  LONG_PTR exStyle = GetWindowLongPtrW(window, GWL_EXSTYLE);
  exStyle &= ~WS_EX_APPWINDOW;
  exStyle |= WS_EX_TOOLWINDOW;
  SetWindowLongPtrW(window, GWL_EXSTYLE, exStyle);

  const int x = GetSystemMetrics(SM_XVIRTUALSCREEN);
  const int y = GetSystemMetrics(SM_YVIRTUALSCREEN);
  const int width = GetSystemMetrics(SM_CXVIRTUALSCREEN);
  const int height = GetSystemMetrics(SM_CYVIRTUALSCREEN);
  SetWindowPos(window, HWND_BOTTOM, x, y, width, height,
               SWP_NOACTIVATE | SWP_FRAMECHANGED | SWP_SHOWWINDOW);
}
'@

$includeMarker = "#ifndef NOMINMAX`r`n#define NOMINMAX`r`n#endif`r`n#include <windows.h>"
if (-not $source.Contains($includeMarker)) {
  $firstInclude = [regex]::Match($source, '(?m)^#include[^\r\n]*')
  if (-not $firstInclude.Success) {
    throw "Could not find the include section in windows/runner/main.cpp."
  }
  $source = $source.Insert($firstInclude.Index, $includeMarker + [Environment]::NewLine)
}

$mainMarker = [regex]::Match($source, '(?m)^(int|wWinMain|int WINAPI|int APIENTRY)[^\r\n]*')
if (-not $mainMarker.Success) {
  $mainMarker = [regex]::Match($source, '(?m)^int\s+main\s*\(')
}
if (-not $mainMarker.Success) {
  throw "Could not locate the Windows runner entry point."
}
$source = $source.Insert($mainMarker.Index, $helper + [Environment]::NewLine)

$attachMarker = "window.SetQuitOnClose(true);"
if (-not $source.Contains($attachMarker)) {
  throw "Could not locate window.SetQuitOnClose(true) in the generated runner."
}
$source = $source.Replace($attachMarker, $attachMarker + [Environment]::NewLine + "  AttachMidnightRavenToDesktop(window.GetHandle());")

Set-Content -Path $mainPath -Value $source -Encoding UTF8
Write-Host "Midnight Raven desktop wallpaper integration installed."

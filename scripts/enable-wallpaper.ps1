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

  // Child-window coordinates are relative to WorkerW, not the virtual desktop.
  const int width = GetSystemMetrics(SM_CXVIRTUALSCREEN);
  const int height = GetSystemMetrics(SM_CYVIRTUALSCREEN);
  SetWindowPos(window, HWND_BOTTOM, 0, 0, width, height,
               SWP_NOACTIVATE | SWP_FRAMECHANGED | SWP_SHOWWINDOW);
  ShowWindow(window, SW_SHOWNA);
  OutputDebugStringW(L"Midnight Raven attached to desktop host.\n");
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
$source = $source.Replace("  AttachMidnightRavenToDesktop(window.GetHandle());", "  AttachMidnightRavenToDesktop(window.GetHandle());" + [Environment]::NewLine + "  const HWND ravenWindow = window.GetHandle();" + [Environment]::NewLine + "  RegisterHotKey(ravenWindow, 1, MOD_CONTROL | MOD_ALT, 'Q');" + [Environment]::NewLine + "  RegisterHotKey(ravenWindow, 2, MOD_CONTROL | MOD_ALT, 'H');")

$messageLoop = [regex]::Match($source, '(?m)^([ ]*)while\s*\(\s*::GetMessage\(&msg,\s*nullptr,\s*0,\s*0\)\s*\)\s*\{')
if ($messageLoop.Success) {
  $indent = $messageLoop.Groups[1].Value + "  "
  $hotkeyHandler = @"
$($indent)if (msg.message == WM_HOTKEY) {
$($indent)  if (msg.wParam == 1) {
$($indent)    ::PostQuitMessage(0);
$($indent)    continue;
$($indent)  }
$($indent)  if (msg.wParam == 2) {
$($indent)    ::ShowWindow(ravenWindow, ::IsWindowVisible(ravenWindow) ? SW_HIDE : SW_SHOWNA);
$($indent)    continue;
$($indent)  }
$($indent)}
"@
  $source = $source.Insert($messageLoop.Index + $messageLoop.Length, [Environment]::NewLine + $hotkeyHandler)
} else {
  throw "Could not locate the Windows message loop for wallpaper keyboard shortcuts."
}
$source = $source.Replace("  return EXIT_SUCCESS;", "  ::UnregisterHotKey(ravenWindow, 1);" + [Environment]::NewLine + "  ::UnregisterHotKey(ravenWindow, 2);" + [Environment]::NewLine + "  return EXIT_SUCCESS;")

Set-Content -Path $mainPath -Value $source -Encoding UTF8
Write-Host "Midnight Raven desktop wallpaper integration installed."

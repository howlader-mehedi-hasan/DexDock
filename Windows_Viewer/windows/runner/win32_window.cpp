#include "win32_window.h"

#include <windows.h>
#include "resource.h"

namespace
{
    constexpr const wchar_t kWindowClassName[] = L"DexDock_Viewer_Window_Class";

    using EnableNonClientDpiScaling = BOOL __stdcall (HWND hwnd);

    int Scale(int source, double scale_factor)
    {
        return static_cast<int>(source * scale_factor);
    }

    void EnableFullDpiSupportIfAvailable(HWND hwnd)
    {
        HMODULE user32_module = LoadLibraryA("User32.dll");
        if (!user32_module)
        {
            return;
        }
        auto enable_non_client_dpi_scaling = reinterpret_cast<EnableNonClientDpiScaling*>(
            GetProcAddress(user32_module, "EnableNonClientDpiScaling")
        );
        if (enable_non_client_dpi_scaling != nullptr)
        {
            enable_non_client_dpi_scaling(hwnd);
        }
        FreeLibrary(user32_module);
    }
}

Win32Window::Win32Window()
{
}

Win32Window::~Win32Window()
{
    Destroy();
}

bool Win32Window::Create(const std::wstring& title, const Point& origin, const Size& size)
{
    Destroy();

    HINSTANCE instance = GetModuleHandle(nullptr);

    WNDCLASS window_class =
    {
    };
    window_class.hCursor = LoadCursor(nullptr, IDC_ARROW);
    window_class.lpszClassName = kWindowClassName;
    window_class.style = CS_HREDRAW | CS_VREDRAW;
    window_class.cbClsExtra = 0;
    window_class.cbWndExtra = 0;
    window_class.hInstance = instance;
    window_class.hIcon = LoadIcon(instance, MAKEINTRESOURCE(IDI_APP_ICON));
    window_class.lpfnWndProc = WndProc;

    RegisterClass(&window_class);

    HWND window = CreateWindow(
        kWindowClassName,
        title.c_str(),
        WS_OVERLAPPEDWINDOW,
        Scale(origin.x, 1.0),
        Scale(origin.y, 1.0),
        Scale(size.width, 1.0),
        Scale(size.height, 1.0),
        nullptr,
        nullptr,
        instance,
        this
    );

    if (!window)
    {
        return false;
    }

    return OnCreate();
}

bool Win32Window::Show()
{
    return ShowWindow(window_handle_, SW_SHOWNORMAL);
}

void Win32Window::Destroy()
{
    if (window_handle_)
    {
        DestroyWindow(window_handle_);
        window_handle_ = nullptr;
    }
}

HWND Win32Window::GetHandle() const
{
    return window_handle_;
}

void Win32Window::SetQuitOnClose(bool quit_on_close)
{
    quit_on_close_ = quit_on_close;
}

RECT Win32Window::GetClientArea() const
{
    RECT frame;
    GetClientRect(window_handle_, &frame);
    return frame;
}

void Win32Window::SetChildContent(HWND content)
{
    child_content_ = content;
    SetParent(content, window_handle_);
    RECT frame = GetClientArea();
    MoveWindow(content, frame.left, frame.top, frame.right - frame.left, frame.bottom - frame.top, TRUE);
    SetFocus(child_content_);
}

bool Win32Window::OnCreate()
{
    return true;
}

void Win32Window::OnDestroy()
{
}

LRESULT Win32Window::MessageHandler(HWND hwnd, UINT const message, WPARAM const wparam, LPARAM const lparam) noexcept
{
    switch (message)
    {
        case WM_SIZE:
        {
            RECT rect = GetClientArea();
            if (child_content_ != nullptr)
            {
                MoveWindow(child_content_, rect.left, rect.top, rect.right - rect.left, rect.bottom - rect.top, TRUE);
            }
            return 0;
        }

        case WM_ACTIVATE:
        {
            if (child_content_ != nullptr)
            {
                SetFocus(child_content_);
            }
            return 0;
        }
    }

    return DefWindowProc(hwnd, message, wparam, lparam);
}

LRESULT CALLBACK Win32Window::WndProc(HWND const window, UINT const message, WPARAM const wparam, LPARAM const lparam) noexcept
{
    if (message == WM_NCCREATE)
    {
        auto window_struct = reinterpret_cast<CREATESTRUCT*>(lparam);
        SetWindowLongPtr(
            window,
            GWLP_USERDATA,
            reinterpret_cast<LONG_PTR>(window_struct->lpCreateParams)
        );

        auto that = static_cast<Win32Window*>(window_struct->lpCreateParams);
        EnableFullDpiSupportIfAvailable(window);
        that->window_handle_ = window;
    }
    else if (Win32Window* that = reinterpret_cast<Win32Window*>(GetWindowLongPtr(window, GWLP_USERDATA)))
    {
        return that->MessageHandler(window, message, wparam, lparam);
    }

    return DefWindowProc(window, message, wparam, lparam);
}

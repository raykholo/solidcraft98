' window.bas - the program's window on a Linux desktop, straight on X11.
'
' FreeBASIC's graphics library can open a window, but one of a fixed size
' that docks and taskbars know by no name. So on a desktop the library only
' keeps the picture (its "null" driver, as in a headless run), and this
' shows it: a window with our name and icon, of any size, that comes back
' where it was. The console, full screen, and screens with a color format
' this doesn't know still use the library's own window.

#inclib "X11"

Const WM_NAME_INSTANCE = "solidcraft98"     ' what packaging/linux/solidcraft98.desktop
Const WM_NAME_CLASS = "SolidCraft98"        ' calls StartupWMClass

Const MIN_W = 640, MIN_H = 480
#ifdef __FB_ARM__
Const DEFAULT_W = 800, DEFAULT_H = 600      ' an early Raspberry Pi draws this fast enough
#else
Const DEFAULT_W = 1280, DEFAULT_H = 800
#endif

Type XULong As UInteger                     ' C's unsigned long: 32 or 64 bits, as here

Type TXSizeHints
    flags As Integer
    x As Long
    y As Long
    w As Long
    h As Long
    minW As Long
    minH As Long
    maxW As Long
    maxH As Long
    incW As Long
    incH As Long
    minAspect(1) As Long
    maxAspect(1) As Long
    baseW As Long
    baseH As Long
    gravity As Long
End Type

Type TXWMHints
    flags As Integer
    takesKeys As Long
    initialState As Long
    iconPixmap As XULong
    iconWindow As XULong
    iconX As Long
    iconY As Long
    iconMask As XULong
    group As XULong
End Type

Type TXClassHint
    resName As ZString Ptr
    resClass As ZString Ptr
End Type

Type TXAttributes                           ' XSetWindowAttributes
    backPixmap As XULong
    backPixel As XULong
    borderPixmap As XULong
    borderPixel As XULong
    bitGravity As Long
    winGravity As Long
    backingStore As Long
    backingPlanes As XULong
    backingPixel As XULong
    saveUnder As Long
    eventMask As Integer
    dontPropagate As Integer
    override As Long
    colormap As XULong
    cursor As XULong
End Type

Type TXColor
    pixel As XULong
    r As UShort
    g As UShort
    b As UShort
    flags As Byte
    pad As Byte
End Type

Type TXVisual                               ' the start of a Visual
    ext As Any Ptr
    id As XULong
    cls As Long
    redMask As XULong
    greenMask As XULong
    blueMask As XULong
End Type

Type TXPixmapFormat
    depth As Long
    bpp As Long
    scanPad As Long
End Type

Type TXImage
    w As Long
    h As Long
    xoffset As Long
    format As Long
    dat As Any Ptr
    byteOrder As Long
    bitmapUnit As Long
    bitOrder As Long
    bitmapPad As Long
    depth As Long
    bytesPerLine As Long
    bpp As Long
    redMask As XULong
    greenMask As XULong
    blueMask As XULong
    ob As Any Ptr
    f(0 To 5) As Any Ptr
End Type

' The kinds of XEvent used here, each with its start in common. An XEvent is
' 24 longs.
Type TXInputEvent                           ' a key, a button, or a move
    kind As Long
    serial As XULong
    sendEvent As Long
    dpy As Any Ptr
    win As XULong
    root As XULong
    subwin As XULong
    when As XULong
    x As Long
    y As Long
    rx As Long
    ry As Long
    state As ULong
    code As ULong                           ' which key or button
    sameScreen As Long
End Type

Type TXConfigureEvent
    kind As Long
    serial As XULong
    sendEvent As Long
    dpy As Any Ptr
    evWin As XULong
    win As XULong
    x As Long
    y As Long
    w As Long
    h As Long
End Type

Type TXClientMessage
    kind As Long
    serial As XULong
    sendEvent As Long
    dpy As Any Ptr
    win As XULong
    messageType As XULong
    format As Long
    l(0 To 4) As Integer
End Type

Union TXEvent
    kind As Long
    inp As TXInputEvent
    cfg As TXConfigureEvent
    msg As TXClientMessage
    longs(0 To 23) As Integer
End Union

Extern "C"
Declare Function XOpenDisplay(ByVal nm As ZString Ptr) As Any Ptr
Declare Function XCloseDisplay(ByVal dpy As Any Ptr) As Long
Declare Function XDefaultRootWindow(ByVal dpy As Any Ptr) As XULong
Declare Function XInternAtom(ByVal dpy As Any Ptr, ByVal nm As ZString Ptr, ByVal onlyIfExists As Long) As XULong
Declare Function XSetErrorHandler(ByVal h As Any Ptr) As Any Ptr
Declare Function XGetGeometry(ByVal dpy As Any Ptr, ByVal w As XULong, ByVal root As XULong Ptr, ByVal x As Long Ptr, ByVal y As Long Ptr, _
    ByVal ww As ULong Ptr, ByVal wh As ULong Ptr, ByVal bw As ULong Ptr, ByVal depth As ULong Ptr) As Long
Declare Function XTranslateCoordinates(ByVal dpy As Any Ptr, ByVal src As XULong, ByVal dst As XULong, ByVal sx As Long, ByVal sy As Long, _
    ByVal dx As Long Ptr, ByVal dy As Long Ptr, ByVal child As XULong Ptr) As Long
Declare Function XGetWindowProperty(ByVal dpy As Any Ptr, ByVal w As XULong, ByVal prop As XULong, ByVal off As Integer, ByVal n As Integer, ByVal del As Long, _
    ByVal reqType As XULong, ByVal actType As XULong Ptr, ByVal actFormat As Long Ptr, ByVal nItems As XULong Ptr, ByVal after As XULong Ptr, ByVal dat As Any Ptr Ptr) As Long
Declare Function XChangeProperty(ByVal dpy As Any Ptr, ByVal w As XULong, ByVal prop As XULong, ByVal typ As XULong, ByVal format As Long, ByVal mode As Long, _
    ByVal dat As Any Ptr, ByVal n As Long) As Long
Declare Function XSetClassHint(ByVal dpy As Any Ptr, ByVal w As XULong, ByVal hint As TXClassHint Ptr) As Long
Declare Sub XSetWMNormalHints(ByVal dpy As Any Ptr, ByVal w As XULong, ByVal hint As TXSizeHints Ptr)
Declare Function XSetWMHints(ByVal dpy As Any Ptr, ByVal w As XULong, ByVal hint As TXWMHints Ptr) As Long
Declare Function XStoreName(ByVal dpy As Any Ptr, ByVal w As XULong, ByVal nm As ZString Ptr) As Long
Declare Function XSetWMProtocols(ByVal dpy As Any Ptr, ByVal w As XULong, ByVal atoms As XULong Ptr, ByVal n As Long) As Long
Declare Function XDefaultScreen(ByVal dpy As Any Ptr) As Long
Declare Function XDefaultVisual(ByVal dpy As Any Ptr, ByVal scr As Long) As TXVisual Ptr
Declare Function XDefaultDepth(ByVal dpy As Any Ptr, ByVal scr As Long) As Long
Declare Function XDefaultGC(ByVal dpy As Any Ptr, ByVal scr As Long) As Any Ptr
Declare Function XListPixmapFormats(ByVal dpy As Any Ptr, ByVal n As Long Ptr) As TXPixmapFormat Ptr
Declare Function XCreateSimpleWindow(ByVal dpy As Any Ptr, ByVal parent As XULong, ByVal x As Long, ByVal y As Long, ByVal w As ULong, ByVal h As ULong, _
    ByVal bw As ULong, ByVal border As XULong, ByVal back As XULong) As XULong
Declare Function XChangeWindowAttributes(ByVal dpy As Any Ptr, ByVal w As XULong, ByVal mask As XULong, ByVal a As TXAttributes Ptr) As Long
Declare Function XCreateBitmapFromData(ByVal dpy As Any Ptr, ByVal w As XULong, ByVal dat As Any Ptr, ByVal ww As ULong, ByVal wh As ULong) As XULong
Declare Function XCreatePixmapCursor(ByVal dpy As Any Ptr, ByVal src As XULong, ByVal mask As XULong, ByVal fg As TXColor Ptr, ByVal bg As TXColor Ptr, ByVal x As ULong, ByVal y As ULong) As XULong
Declare Function XMapWindow(ByVal dpy As Any Ptr, ByVal w As XULong) As Long
Declare Function XInitImage(ByVal img As TXImage Ptr) As Long
Declare Function XPutImage(ByVal dpy As Any Ptr, ByVal w As XULong, ByVal gc As Any Ptr, ByVal img As TXImage Ptr, ByVal sx As Long, ByVal sy As Long, _
    ByVal dx As Long, ByVal dy As Long, ByVal ww As ULong, ByVal wh As ULong) As Long
Declare Function XPending(ByVal dpy As Any Ptr) As Long
Declare Function XNextEvent(ByVal dpy As Any Ptr, ByVal ev As TXEvent Ptr) As Long
Declare Function XLookupString(ByVal ev As TXInputEvent Ptr, ByVal buf As Any Ptr, ByVal n As Long, ByVal ks As XULong Ptr, ByVal st As Any Ptr) As Long
Declare Function XFlush(ByVal dpy As Any Ptr) As Long
Declare Function XSync(ByVal dpy As Any Ptr, ByVal discard As Long) As Long
Declare Function XFree(ByVal p As Any Ptr) As Long
Declare Function sys_getpid Alias "getpid" () As Long
End Extern

Const XA_ATOM = 4, XA_CARDINAL = 6
Enum
    X_KEY = 2
    X_BUTTON_DOWN = 4
    X_BUTTON_UP
    X_MOTION
    X_ENTER
    X_LEAVE
    X_EXPOSE = 12
    X_CONFIGURE = 22
    X_MESSAGE = 33
End Enum

Dim Shared XD As Any Ptr                    ' the connection to the X server
Dim Shared XW As XULong                     ' our window, 0 if there isn't one
Dim Shared As XULong XDeleteMsg             ' "the close box was clicked"
Dim Shared As Long XBpp                     ' bits for each pixel: 32 or 16
Dim Shared As Long XGreenBits               ' of 16: 5 or 6 for green
Dim Shared As UShort Ptr XBuf16             ' the picture in 16 bits
Dim Shared As Long WinSaves                 ' remember size and place (not with --size)
Dim Shared As Long WinX, WinY, WinW, WinH   ' the window when it isn't maximized
Dim Shared As Boolean WinPlaced             ' WinX and WinY mean something
Dim Shared As Boolean WinMax                ' maximized

' Xlib ends the program when the X server answers with an error, even one
' about a property. Not worth losing a part over.
Function WinXError Cdecl (ByVal dpy As Any Ptr, ByVal ev As Any Ptr) As Long
    Return 0
End Function

Function WinConnect() As Boolean
    If XD Then Return True
    XD = XOpenDisplay(0)
    If XD Then XSetErrorHandler @WinXError
    Return XD <> 0
End Function

' Reads up to 4 numbers of a window property. Returns how many there are.
Function WinProp(ByVal w As XULong, ByRef nm As String, ByVal typ As XULong, v() As XULong) As Long
    Dim As XULong t, n, rest
    Dim As Long f, i, got
    Dim As Any Ptr p
    If XGetWindowProperty(XD, w, XInternAtom(XD, nm, 0), 0, UBound(v) + 1, 0, typ, @t, @f, @n, @rest, @p) <> 0 Then Return 0
    If p Then
        If f = 32 Then
            For i = 0 To n - 1: v(i) = Cast(XULong Ptr, p)[i]: Next
            got = n
        End If
        XFree p
    End If
    Return got
End Function

' The part of the screen that panels leave free.
Sub WinWorkArea(ByRef x As Long, ByRef y As Long, ByRef w As Long, ByRef h As Long)
    Dim v(0 To 3) As XULong
    Dim As XULong root = XDefaultRootWindow(XD)
    Dim As ULong rw, rh, bw, dp
    Dim As Long rx, ry
    XGetGeometry XD, root, @root, @rx, @ry, @rw, @rh, @bw, @dp
    x = 0: y = 0: w = rw: h = rh
    If WinProp(root, "_NET_WORKAREA", XA_CARDINAL, v()) = 4 AndAlso v(2) > 0 AndAlso v(3) > 0 Then x = v(0): y = v(1): w = v(2): h = v(3)
End Sub

' Before the window is made: last time's size, or one that suits the screen.
Sub WinChooseSize(ByRef w As Long, ByRef h As Long)
    If Not WinConnect() Then Exit Sub
    Dim As Long ax, ay, aw, ah
    WinWorkArea ax, ay, aw, ah
    aw -= 10: ah -= 40                      ' room for the frame and title bar
    w = Val(Setting("window.width")): h = Val(Setting("window.height"))
    If w < MIN_W Or h < MIN_H Then w = DEFAULT_W: h = DEFAULT_H
    If w > aw Then w = aw
    If h > ah Then h = ah
    If w < MIN_W Then w = MIN_W
    If h < MIN_H Then h = MIN_H
    ' the place too, if the title bar would still be on the screen
    If Len(Setting("window.x")) > 0 And Len(Setting("window.y")) > 0 Then
        WinX = Val(Setting("window.x")): WinY = Val(Setting("window.y"))
        WinPlaced = WinX > ax - w + 100 And WinX < ax + aw - 100 And WinY >= ay And WinY < ay + ah - 40
    End If
    WinMax = Setting("window.maximized") = "1"
End Sub

' The icon, for the taskbar and the dock: our 16 x 16 art, and whole
' multiples of it.
Sub WinSetIcon()
    Static scales(0 To 4) As Long = {1, 2, 3, 4, 8}
    Dim As Long k = IconIndex("App"), i, n, x, y
    For i = 0 To 4: n += 2 + (16 * scales(i)) ^ 2: Next
    Dim d(0 To n - 1) As XULong
    n = 0
    For i = 0 To 4
        Dim As Long sz = 16 * scales(i)
        d(n) = sz: d(n + 1) = sz: n += 2
        For y = 0 To sz - 1
            For x = 0 To sz - 1
                Dim As Long ch = IconArt(k, y \ scales(i))[x \ scales(i)]
                If ch <> Asc(".") Then d(n) = QB(IIf(ch <= Asc("9"), ch - Asc("0"), ch - Asc("A") + 10))
                n += 1
            Next
        Next
    Next
    XChangeProperty XD, XW, XInternAtom(XD, "_NET_WM_ICON", 0), XA_CARDINAL, 32, 0, @d(0), n
End Sub

Function WinIsMaximized() As Boolean
    Dim v(0 To 15) As XULong
    Dim As Long i, n = WinProp(XW, "_NET_WM_STATE", XA_ATOM, v()), hit
    Dim As XULong a = XInternAtom(XD, "_NET_WM_STATE_MAXIMIZED_VERT", 0), b = XInternAtom(XD, "_NET_WM_STATE_MAXIMIZED_HORZ", 0)
    For i = 0 To n - 1
        If v(i) = a Or v(i) = b Then hit += 1
    Next
    Return hit = 2
End Function

' Opens the window. False if this screen isn't one we can draw on.
Function WinOpen(ByVal w As Long, ByVal h As Long, ByVal saves As Long) As Boolean
    If Not WinConnect() Then Return False
    Dim As Long scr = XDefaultScreen(XD), depth = XDefaultDepth(XD, scr), i, n
    Dim As TXVisual Ptr vis = XDefaultVisual(XD, scr)
    Dim As TXPixmapFormat Ptr pf = XListPixmapFormats(XD, @n)
    For i = 0 To n - 1
        If pf[i].depth = depth Then XBpp = pf[i].bpp
    Next
    If pf Then XFree pf
    If XBpp = 32 Then
        If vis->redMask <> &hFF0000 Or vis->greenMask <> &hFF00 Or vis->blueMask <> &hFF Then Return False
    ElseIf XBpp = 16 Then
        If vis->blueMask <> 31 Or (vis->greenMask <> &h7E0 And vis->greenMask <> &h3E0) Then Return False
        XGreenBits = IIf(vis->greenMask = &h7E0, 6, 5)
    Else
        Return False
    End If
    XW = XCreateSimpleWindow(XD, XDefaultRootWindow(XD), WinX, WinY, w, h, 0, 0, 0)
    If XW = 0 Then Return False
    WinSaves = saves: WinW = w: WinH = h
    ' no background, so nothing flashes; the corner stays put while it's resized;
    ' and no pointer, because we draw our own
    Dim a As TXAttributes, black As TXColor
    Dim As ULong nothing_ = 0
    Dim As XULong bm = XCreateBitmapFromData(XD, XW, @nothing_, 1, 1)
    a.bitGravity = 1
    a.cursor = XCreatePixmapCursor(XD, bm, bm, @black, @black, 0, 0)
    a.eventMask = 1 Or 4 Or 8 Or 16 Or 32 Or 64 Or (1 Shl 15) Or (1 Shl 17)   ' keys, buttons, in and out, moves, exposure, size
    XChangeWindowAttributes XD, XW, 1 Or 16 Or (1 Shl 11) Or (1 Shl 14), @a
    ' who we are, before any dock or taskbar sees the window
    Dim hint As TXSizeHints, ch As TXClassHint, wh As TXWMHints
    Dim As ZString * 16 nm = WM_NAME_INSTANCE, cl = WM_NAME_CLASS
    ch.resName = @nm: ch.resClass = @cl
    XSetClassHint XD, XW, @ch
    XStoreName XD, XW, APP_NAME
    WinSetIcon
    Dim As XULong pid = sys_getpid(), v(0 To 1)
    XChangeProperty XD, XW, XInternAtom(XD, "_NET_WM_PID", 0), XA_CARDINAL, 32, 0, @pid, 1
    wh.flags = 1: wh.takesKeys = 1
    XSetWMHints XD, XW, @wh
    XDeleteMsg = XInternAtom(XD, "WM_DELETE_WINDOW", 0)
    XSetWMProtocols XD, XW, @XDeleteMsg, 1
    ' any size from the smallest that everything fits in
    hint.flags = 8 Or 16 Or 512: hint.w = w: hint.h = h
    hint.minW = MIN_W: hint.minH = MIN_H: hint.gravity = 1
    If WinPlaced Then hint.flags Or= 1: hint.x = WinX: hint.y = WinY
    XSetWMNormalHints XD, XW, @hint
    If WinMax Then
        v(0) = XInternAtom(XD, "_NET_WM_STATE_MAXIMIZED_VERT", 0): v(1) = XInternAtom(XD, "_NET_WM_STATE_MAXIMIZED_HORZ", 0)
        XChangeProperty XD, XW, XInternAtom(XD, "_NET_WM_STATE", 0), XA_ATOM, 32, 0, @v(0), 2
    End If
    PointerAway = True                      ' until it comes in
    XMapWindow XD, XW
    XFlush XD
    Return True
End Function

' Shows rows y1 to y2 of the picture.
Sub WinPresent(ByVal y1 As Long, ByVal y2 As Long)
    If XW = 0 Then Exit Sub
    Dim As Long w, h, pitch, x, y
    Dim img As TXImage
    ScreenInfo w, h, , , pitch
    If y1 < 0 Then y1 = 0
    If y2 > h - 1 Then y2 = h - 1
    If y1 > y2 Then Exit Sub
    img.w = w: img.h = h: img.format = 2: img.bitmapUnit = 32: img.bitmapPad = 32
    img.depth = XDefaultDepth(XD, XDefaultScreen(XD)): img.bpp = XBpp
    img.dat = ScreenPtr(): img.bytesPerLine = pitch
    If XBpp = 16 Then
        Static As Long have
        Dim As Long stride = (w + 1) And Not 1
        If have < stride * h Then have = stride * h: XBuf16 = Reallocate(XBuf16, have * 2)
        For y = y1 To y2
            Dim As ULong Ptr src = ScreenPtr() + y * pitch
            Dim As UShort Ptr dst = XBuf16 + y * stride
            For x = 0 To w - 1
                Dim As ULong c = src[x]
                If XGreenBits = 6 Then
                    dst[x] = ((c Shr 8) And &hF800) Or ((c Shr 5) And &h7E0) Or ((c Shr 3) And 31)
                Else
                    dst[x] = ((c Shr 9) And &h7C00) Or ((c Shr 6) And &h3E0) Or ((c Shr 3) And 31)
                End If
            Next
        Next
        img.dat = XBuf16: img.bytesPerLine = stride * 2
    End If
    XInitImage @img
    XPutImage XD, XW, XDefaultGC(XD, XDefaultScreen(XD)), @img, 0, y1, 0, y1, w, y2 - y1 + 1
    XFlush XD
End Sub

Function KeysymToKey(ByVal ks As XULong) As Long
    Select Case ks
    Case &hFF1B: Return K_ESC
    Case &hFF0D, &hFF8D: Return K_ENTER
    Case &hFF09, &hFE20: Return K_TAB       ' &hFE20: Shift+Tab
    Case &hFF08: Return K_BACK
    Case &hFF52, &hFF97: Return K_UP        ' the second of each: the number pad
    Case &hFF54, &hFF99: Return K_DOWN
    Case &hFF51, &hFF96: Return K_LEFT
    Case &hFF53, &hFF98: Return K_RIGHT
    Case &hFF50, &hFF95: Return K_HOME
    Case &hFF57, &hFF9C: Return K_END
    Case &hFF55, &hFF9A: Return K_PGUP
    Case &hFF56, &hFF9B: Return K_PGDN
    Case &hFFFF, &hFF9F: Return K_DEL
    Case &hFF63, &hFF9E: Return K_INS
    Case &hFFBE To &hFFC9: Return K_F1 + ks - &hFFBE
    Case &h20: Return K_SPACE
    Case &h61 To &h7A: Return ks - &h20     ' a letter, whatever Ctrl makes of it
    End Select
    Return 0
End Function

' The next thing the window has to say, as an event. False when there's nothing.
Function WinPoll(ByRef ev As UIEvent) As Boolean
    Dim e As TXEvent
    Static As Long newW, newH
    Dim As Boolean shown = True
    Do While XPending(XD) > 0
        XNextEvent XD, @e
        Select Case e.kind
        Case X_KEY
            Dim As XULong ks
            Dim As ZString * 16 buf
            Dim As Long n = XLookupString(@e.inp, @buf, 15, @ks, 0)
            ev.kind = EV_KEY
            ev.key = KeysymToKey(ks)
            If n = 1 AndAlso buf[0] >= 32 AndAlso buf[0] <> 127 Then
                ev.ch = Chr(buf[0])
                If ev.key = 0 Then ev.key = Asc(UCase(ev.ch))
            End If
            If ev.key = 0 Then Continue Do
        Case X_BUTTON_DOWN, X_BUTTON_UP
            ev.x = e.inp.x: ev.y = e.inp.y
            Select Case e.inp.code
            Case 1: ev.btn = 1
            Case 2: ev.btn = 4
            Case 3: ev.btn = 2
            Case 4, 5
                If e.kind = X_BUTTON_UP Then Continue Do
                ev.kind = EV_WHEEL: ev.wheel = IIf(e.inp.code = 4, 1, -1)
            Case Else: Continue Do
            End Select
            If ev.btn Then ev.kind = IIf(e.kind = X_BUTTON_DOWN, EV_DOWN, EV_UP)
        Case X_MOTION
            ev.kind = EV_MOVE: ev.x = e.inp.x: ev.y = e.inp.y
            PointerAway = False
        Case X_ENTER, X_LEAVE
            ' elsewhere the desktop draws its own pointer, and one is enough
            PointerAway = (e.kind = X_LEAVE): NeedRedraw = True
            Continue Do
        Case X_EXPOSE
            shown = False
            Continue Do
        Case X_CONFIGURE
            newW = e.cfg.w: newH = e.cfg.h
            Continue Do
        Case X_MESSAGE
            If e.msg.format <> 32 OrElse e.msg.l(0) <> XDeleteMsg Then Continue Do
            ev.kind = EV_CLOSE
        Case Else
            Continue Do
        End Select
        If ev.kind <> EV_CLOSE Then
            ev.shift = (e.inp.state And 1) <> 0
            ev.ctrl = (e.inp.state And 4) <> 0
            ev.alt = (e.inp.state And 8) <> 0
            If ev.ctrl And ev.kind = EV_KEY Then ev.ch = ""
        End If
        If Not shown Then NeedRedraw = True
        Return True
    Loop
    If Not shown Then NeedRedraw = True
    ' the last size of a drag, not every one on the way
    If newW > 0 And (newW <> ScrW Or newH <> ScrH) Then
        If ScreenRes(newW, newH, 32) = 0 Then
            PtrX = -1000: PtrY = -1000
            Relayout newW, newH
        ElseIf ScreenRes(ScrW, ScrH, 32) <> 0 Then
            End 1
        End If
    End If
    newW = 0: newH = 0
    Return False
End Function

' While the splash is up, nobody asks for events; the window still has to be
' drawn when the desktop uncovers it.
Sub WinWait(ByVal ms As Long)
    Dim e As TXEvent
    Dim As Double t = Timer
    Do
        If XW Then
            If XPending(XD) > 0 Then WinPresent 0, ScrH - 1
        End If
        Sleep 15, 1
    Loop While Timer - t < ms / 1000 And Timer >= t
End Sub

Sub WinSave()
    If WinSaves = 0 Or XW = 0 Or Not WinPlaced Then Exit Sub
    Dim As Long c
    c = PutSetting("window.x", Str(WinX))
    c Or= PutSetting("window.y", Str(WinY))
    c Or= PutSetting("window.width", Str(WinW))
    c Or= PutSetting("window.height", Str(WinH))
    c Or= PutSetting("window.maximized", IIf(WinMax, "1", "0"))
    If c Then SaveSettings
End Sub

' Called on every turn of the event loop: a few times a second, looks where
' the window is, and once it has held still, remembers it.
Sub WinTick()
    Static As Double due
    Static As Long lx, ly, lw, lh
    If XW = 0 Or WinSaves = 0 Then Exit Sub
    If Timer < due And Timer > due - 1 Then Exit Sub
    due = Timer + 0.2
    Dim As XULong root, child
    Dim As Long x, y
    Dim As ULong w, h, bw, dp
    Dim fr(0 To 3) As XULong
    If XGetGeometry(XD, XW, @root, @x, @y, @w, @h, @bw, @dp) = 0 Then Exit Sub
    XTranslateCoordinates XD, XW, root, 0, 0, @x, @y, @child
    If WinProp(XW, "_NET_FRAME_EXTENTS", XA_CARDINAL, fr()) = 4 Then x -= fr(0): y -= fr(2)
    If x <> lx Or y <> ly Or w <> lw Or h <> lh Then lx = x: ly = y: lw = w: lh = h: Exit Sub
    WinMax = WinIsMaximized()
    If Not WinMax Then WinX = x: WinY = y: WinW = w: WinH = h
    WinPlaced = True
    WinSave
End Sub

Sub WinClose()
    If XD Then XCloseDisplay XD
    XD = 0: XW = 0
End Sub

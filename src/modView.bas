Attribute VB_Name = "modView"
' modView - projects the edges and draws them on a PictureBox, one Line at a
' time. (View > Shaded is in modShade.)
'
' A view can have the whole picture or one pane of it: View > Four View
' splits the picture into Front, Top, Right and Isometric, the way the
' workstation programs did, and each pane is a TView with its own rectangle.
Option Explicit

Public Type TView
    Yaw As Double       ' degrees, about Z
    Pitch As Double     ' degrees, down from the horizon
    Zoom As Double      ' pixels per mm
    PanX As Double      ' pixels
    PanY As Double
    PaneX As Single     ' the pane, in pixels; PaneW = 0 means the whole picture
    PaneY As Single
    PaneW As Single
    PaneH As Single
End Type

Public Const ISO_YAW As Double = 135      ' looking at the front, right and top
Public Const ISO_PITCH As Double = 35.264

Public ViewFour As Boolean                ' View > Four View

' The pane's size, and its middle, in pixels.
Public Function PaneWidth(v As TView, pic As PictureBox) As Single
    If v.PaneW > 0 Then PaneWidth = v.PaneW Else PaneWidth = pic.ScaleWidth
End Function

Public Function PaneHeight(v As TView, pic As PictureBox) As Single
    If v.PaneW > 0 Then PaneHeight = v.PaneH Else PaneHeight = pic.ScaleHeight
End Function

Private Sub PaneMiddle(v As TView, pic As PictureBox, cx As Double, cy As Double)
    cx = v.PaneX + PaneWidth(v, pic) / 2
    cy = v.PaneY + PaneHeight(v, pic) / 2
End Sub

Public Sub ResetView(v As TView)
    v.Yaw = ISO_YAW
    v.Pitch = ISO_PITCH
    v.Zoom = 3
    v.PanX = 0
    v.PanY = 0
End Sub

' 3D mm -> 2D pixels, before zoom and pan. sx right, sy up.
Public Sub ProjectRaw(v As TView, ByVal x As Double, ByVal y As Double, ByVal z As Double, sx As Double, sy As Double)
    Dim cy As Double, sy_ As Double, cp As Double, sp As Double, x1 As Double, y1 As Double
    cy = Cos(v.Yaw * PI / 180): sy_ = Sin(v.Yaw * PI / 180)
    cp = Cos(v.Pitch * PI / 180): sp = Sin(v.Pitch * PI / 180)
    x1 = x * cy - y * sy_
    y1 = x * sy_ + y * cy
    sx = -x1
    sy = z * cp - y1 * sp
End Sub

' The view's directions in model space: toward the eye, screen right, screen up.
Public Sub ViewAxes(v As TView, ex As Double, ey As Double, ez As Double, _
                    rx As Double, ry As Double, rz As Double, ux As Double, uy As Double, uz As Double)
    Dim cy As Double, sy_ As Double, cp As Double, sp As Double
    cy = Cos(v.Yaw * PI / 180): sy_ = Sin(v.Yaw * PI / 180)
    cp = Cos(v.Pitch * PI / 180): sp = Sin(v.Pitch * PI / 180)
    ex = sy_ * cp: ey = cy * cp: ez = sp
    rx = -cy: ry = sy_: rz = 0
    ux = -sy_ * sp: uy = -cy * sp: uz = cp
End Sub

' 3D mm -> pixel position, and depth (bigger is nearer), for the shaded view.
Public Sub ProjectPixel(v As TView, pic As PictureBox, ByVal x As Double, ByVal y As Double, ByVal z As Double, _
                        px As Double, py As Double, dep As Double)
    Dim sx As Double, sy As Double, ex As Double, ey As Double, ez As Double
    Dim rx As Double, ry As Double, rz As Double, ux As Double, uy As Double, uz As Double
    Dim cx As Double, cy As Double
    ProjectRaw v, x, y, z, sx, sy
    PaneMiddle v, pic, cx, cy
    px = cx + v.PanX + sx * v.Zoom
    py = cy + v.PanY - sy * v.Zoom
    ViewAxes v, ex, ey, ez, rx, ry, rz, ux, uy, uz
    dep = x * ex + y * ey + z * ez
End Sub

Private Sub ToScreen(v As TView, pic As PictureBox, ByVal x As Double, ByVal y As Double, ByVal z As Double, px As Single, py As Single)
    Dim sx As Double, sy As Double, cx As Double, cy As Double
    ProjectRaw v, x, y, z, sx, sy
    PaneMiddle v, pic, cx, cy
    px = cx + v.PanX + sx * v.Zoom
    py = cy + v.PanY - sy * v.Zoom
End Sub

' A line, cut off at the edges of the view's pane so it doesn't wander into
' the next one. (Liang and Barsky's way, from 1984.)
Private Sub PaneLine(v As TView, pic As PictureBox, ByVal ax As Single, ByVal ay As Single, ByVal bx As Single, ByVal by As Single, ByVal c As Long)
    Dim t0 As Double, t1 As Double, dx As Double, dy As Double
    If v.PaneW <= 0 Then
        pic.Line (ax, ay)-(bx, by), c
        Exit Sub
    End If
    t0 = 0: t1 = 1
    dx = bx - ax: dy = by - ay
    If Not ClipT(-dx, ax - v.PaneX, t0, t1) Then Exit Sub
    If Not ClipT(dx, v.PaneX + v.PaneW - 1 - ax, t0, t1) Then Exit Sub
    If Not ClipT(-dy, ay - v.PaneY, t0, t1) Then Exit Sub
    If Not ClipT(dy, v.PaneY + v.PaneH - 1 - ay, t0, t1) Then Exit Sub
    pic.Line (ax + t0 * dx, ay + t0 * dy)-(ax + t1 * dx, ay + t1 * dy), c
End Sub

Private Function ClipT(ByVal p As Double, ByVal q As Double, t0 As Double, t1 As Double) As Boolean
    Dim r As Double
    If p = 0 Then
        ClipT = (q >= 0)
        Exit Function
    End If
    r = q / p
    If p < 0 Then
        If r > t1 Then Exit Function
        If r > t0 Then t0 = r
    Else
        If r < t0 Then Exit Function
        If r < t1 Then t1 = r
    End If
    ClipT = True
End Function

' Zoom and pan so every edge fits, with a margin.
Public Sub FitView(v As TView, pic As PictureBox, e() As TEdge, ByVal n As Long)
    Dim i As Long, sx As Double, sy As Double
    Dim minX As Double, maxX As Double, minY As Double, maxY As Double
    Dim w As Double, h As Double
    If n = 0 Then
        v.Zoom = 3: v.PanX = 0: v.PanY = 0
        Exit Sub
    End If
    minX = 1E+30: minY = 1E+30: maxX = -1E+30: maxY = -1E+30
    For i = 0 To n - 1
        ProjectRaw v, e(i).X1, e(i).Y1, e(i).Z1, sx, sy
        GrowBox sx, sy, minX, maxX, minY, maxY
        ProjectRaw v, e(i).X2, e(i).Y2, e(i).Z2, sx, sy
        GrowBox sx, sy, minX, maxX, minY, maxY
    Next i
    w = maxX - minX: h = maxY - minY
    If w < 1 Then w = 1
    If h < 1 Then h = 1
    v.Zoom = 0.8 * PaneWidth(v, pic) / w
    If 0.8 * PaneHeight(v, pic) / h < v.Zoom Then v.Zoom = 0.8 * PaneHeight(v, pic) / h
    v.PanX = -(minX + maxX) / 2 * v.Zoom
    v.PanY = (minY + maxY) / 2 * v.Zoom
End Sub

Private Sub GrowBox(ByVal x As Double, ByVal y As Double, minX As Double, maxX As Double, minY As Double, maxY As Double)
    If x < minX Then minX = x
    If x > maxX Then maxX = x
    If y < minY Then minY = y
    If y > maxY Then maxY = y
End Sub

' Draws the view: the whole picture is cleared first, a pane isn't (the
' caller clears the picture once and draws all four).
Public Sub DrawScene(v As TView, pic As PictureBox, e() As TEdge, ByVal n As Long)
    Dim i As Long, ax As Single, ay As Single, bx As Single, by As Single
    If v.PaneW <= 0 Then pic.Cls
    DrawGrid v, pic
    pic.DrawWidth = 1
    For i = 0 To n - 1
        ToScreen v, pic, e(i).X1, e(i).Y1, e(i).Z1, ax, ay
        ToScreen v, pic, e(i).X2, e(i).Y2, e(i).Z2, bx, by
        PaneLine v, pic, ax, ay, bx, by, e(i).Color
    Next i
    DrawTriad v, pic
End Sub

Public Sub DrawEdge(v As TView, pic As PictureBox, e As TEdge)
    Dim ax As Single, ay As Single, bx As Single, by As Single
    ToScreen v, pic, e.X1, e.Y1, e.Z1, ax, ay
    ToScreen v, pic, e.X2, e.Y2, e.Z2, bx, by
    PaneLine v, pic, ax, ay, bx, by, e.Color
End Sub

' A faint floor grid, 10 mm squares, so an empty part isn't just grey.
Private Sub DrawGrid(v As TView, pic As PictureBox)
    Dim i As Integer, ax As Single, ay As Single, bx As Single, by As Single
    Const G As Double = 50
    For i = -5 To 5
        ToScreen v, pic, i * 10, -G, 0, ax, ay
        ToScreen v, pic, i * 10, G, 0, bx, by
        PaneLine v, pic, ax, ay, bx, by, &HB8B8B8
        ToScreen v, pic, -G, i * 10, 0, ax, ay
        ToScreen v, pic, G, i * 10, 0, bx, by
        PaneLine v, pic, ax, ay, bx, by, &HB8B8B8
    Next i
End Sub

' X red, Y green, Z blue, bottom left. Drawn without zoom so it stays the same
' size. Looking straight along an axis, that one is a dot and has no letter.
Private Sub DrawTriad(v As TView, pic As PictureBox)
    Dim ox As Single, oy As Single, sx As Double, sy As Double
    ox = v.PaneX + 40: oy = v.PaneY + PaneHeight(v, pic) - 40
    ProjectRaw v, 25, 0, 0, sx, sy
    If Abs(sx) + Abs(sy) > 1 Then TriadArm pic, ox, oy, sx, sy, "X", vbRed
    ProjectRaw v, 0, 25, 0, sx, sy
    If Abs(sx) + Abs(sy) > 1 Then TriadArm pic, ox, oy, sx, sy, "Y", &H8000&
    ProjectRaw v, 0, 0, 25, sx, sy
    If Abs(sx) + Abs(sy) > 1 Then TriadArm pic, ox, oy, sx, sy, "Z", vbBlue
End Sub

Private Sub TriadArm(pic As PictureBox, ByVal ox As Single, ByVal oy As Single, ByVal sx As Double, ByVal sy As Double, ByVal s As String, ByVal c As Long)
    pic.Line (ox, oy)-(ox + sx, oy - sy), c
    TextAt pic, ox + sx + 2, oy - sy - 6, s, c
End Sub

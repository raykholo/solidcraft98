VERSION 5.00
Object = "{831FDD16-0C5C-11D2-A9FC-0000F8754DA1}#2.0#0"; "MSCOMCTL.OCX"
Begin VB.Form frmPart
   Caption         =   "Part"
   ClientHeight    =   6000
   ClientLeft      =   60
   ClientTop       =   345
   ClientWidth     =   9000
   KeyPreview      =   -1  'True
   LinkTopic       =   "Form1"
   MaxButton       =   0   'False
   MDIChild        =   -1  'True
   Begin MSComctlLib.TreeView tvwTree
      Height          =   4200
      Left            =   0
      TabIndex        =   0
      Top             =   0
      Width           =   2400
      _ExtentX        =   4233
      _ExtentY        =   7408
      _Version        =   393217
      HideSelection   =   0   'False
      Indentation     =   353
      LabelEdit       =   1
      LineStyle       =   1
      Style           =   6
      Appearance      =   1
   End
   Begin VB.PictureBox picView
      AutoRedraw      =   -1  'True
      BackColor       =   &H00E0E0E0&
      Height          =   4200
      Left            =   2460
      MousePointer    =   15  'Size All
      ScaleHeight     =   276
      ScaleMode       =   3  'Pixel
      ScaleWidth      =   432
      TabIndex        =   1
      Top             =   0
      Width           =   6540
   End
   Begin MSComctlLib.ListView lvwTimeline
      Height          =   1740
      Left            =   0
      TabIndex        =   2
      Top             =   4260
      Width           =   9000
      _ExtentX        =   15875
      _ExtentY        =   3069
      View            =   3
      LabelEdit       =   1
      LabelWrap       =   -1  'True
      HideSelection   =   0   'False
      FullRowSelect   =   -1  'True
      GridLines       =   -1  'True
      _Version        =   393217
      Appearance      =   1
   End
End
Attribute VB_Name = "frmPart"
Attribute VB_GlobalNameSpace = False
Attribute VB_Creatable = False
Attribute VB_PredeclaredId = True
Attribute VB_Exposed = False
' frmPart - one part: feature tree on the left, the viewport (wireframe or
' shaded) on the right, timeline along the bottom. The design itself lives
' in modDoc.
Option Explicit

Public DocIndex As Integer

Private mView As TView
Private mEdges() As TEdge
Private mEdgeCount As Long
Private mDragging As Boolean
Private mDragX As Single, mDragY As Single
Private mDragButton As Integer
Private mFrames As Long, mFrameStart As Single
Private mLastDraw As Single
Private mRegenTries As Integer
Private mKonami As Integer
Private mSelected As Integer      ' feature picked in the tree or timeline
Private mTris() As TTri           ' the part as triangles, for View > Shaded
Private mTriCount As Long
Private mFaces() As Long
Private mMeshOk As Boolean
Private mMoved As Boolean
Private mSpinning As Boolean
Private mPane(0 To 3) As TView    ' View > Four View: Front, Top, Right, Isometric
Private mActive As Integer        ' the pane the drag started in

Private Const GAP As Single = 60
Private Const PANE_GAP As Single = 4         ' pixels between the panes
Private Const PANE_ISO As Integer = 3

Public Sub Attach(ByVal slot As Integer)
    Dim n As Integer, i As Integer
    ResetView mView
    InitPanes
    ' The first part fills the frame. (Not maximised: a maximised MDI child
    ' loses the menus under twinBASIC, so there's no Maximize button.)
    ' Later ones cascade, like Window > Cascade would.
    For i = 1 To MAX_DOCS
        If DocInUse(i) And i <> slot Then n = n + 1
    Next i
    If n = 0 Then
        Move 0, 0, frmMain.ScaleWidth, frmMain.ScaleHeight
    Else
        Move n * 360, n * 360, frmMain.ScaleWidth * 0.85, frmMain.ScaleHeight * 0.85
    End If
    DocIndex = slot          ' only now, so the Move above doesn't draw (or shade) the part unfitted
    RefreshAll True
End Sub

Private Sub Form_Load()
    ClassicLook Me
    ReDim mEdges(0 To 0)
    With lvwTimeline.ColumnHeaders
        .Add , , "#", 500
        .Add , , "Feature", 1600
        .Add , , "Type", 1800
        .Add , , "Parameters", 3700
        .Add , , "Status", 2100
    End With
End Sub

' The header captions can go missing when the list is first moved, so put them back.
Private Sub ColumnTitles()
    Dim t() As String, i As Integer
    t = Split("#|Feature|Type|Parameters|Status", "|")
    For i = 0 To UBound(t)
        If i + 1 <= lvwTimeline.ColumnHeaders.Count Then
            If lvwTimeline.ColumnHeaders(i + 1).Text <> t(i) Then lvwTimeline.ColumnHeaders(i + 1).Text = t(i)
        End If
    Next i
End Sub

' After a save: the title may have changed, the shape hasn't, so the
' picture (which may have taken seconds to shade) stays.
Public Sub RefreshNames()
    If DocIndex = 0 Then Exit Sub
    Caption = DocTitle(DocIndex)
    FillTree
    FillTimeline
End Sub

' Rebuilds the tree, the timeline and the picture from the design.
Public Sub RefreshAll(ByVal bFit As Boolean)
    Dim d As Integer
    d = DocIndex
    If d = 0 Then Exit Sub
    Caption = DocTitle(d)
    If mSelected > Docs(d).Count Then mSelected = 0
    FillTree
    FillTimeline
    mEdgeCount = Regenerate(Docs(d), mEdges)
    mMeshOk = False
    If bFit Then FitAll
    Redraw
End Sub

' ---- Four View ----

' Front looks along +Y, Top straight down, Right along -X, as on a drawing.
' The Isometric pane starts where the single view starts.
Private Sub InitPanes()
    Dim k As Integer
    For k = 0 To 3
        ResetView mPane(k)
    Next k
    mPane(0).Yaw = 180: mPane(0).Pitch = 0
    mPane(1).Yaw = 180: mPane(1).Pitch = 90
    mPane(2).Yaw = 90: mPane(2).Pitch = 0
End Sub

Public Function PaneName(ByVal k As Integer) As String
    PaneName = Choose(k + 1, "Front", "Top", "Right", "Isometric")
End Function

' Third angle, the way the drawings were laid out: Top over Front, Right
' beside Front, and the Isometric in the corner that's left.
Private Sub LayoutPanes()
    Dim w As Single, h As Single, lw As Single, th As Single
    w = picView.ScaleWidth: h = picView.ScaleHeight
    lw = Int((w - PANE_GAP) / 2): th = Int((h - PANE_GAP) / 2)
    SetPane mPane(1), 0, 0, lw, th
    SetPane mPane(PANE_ISO), lw + PANE_GAP, 0, w - lw - PANE_GAP, th
    SetPane mPane(0), 0, th + PANE_GAP, lw, h - th - PANE_GAP
    SetPane mPane(2), lw + PANE_GAP, th + PANE_GAP, w - lw - PANE_GAP, h - th - PANE_GAP
End Sub

Private Sub SetPane(v As TView, ByVal x As Single, ByVal y As Single, ByVal w As Single, ByVal h As Single)
    v.PaneX = x: v.PaneY = y
    If w < 1 Then w = 1
    If h < 1 Then h = 1
    v.PaneW = w: v.PaneH = h
End Sub

' The pane at (x, y) in the picture.
Private Function PaneAt(ByVal x As Single, ByVal y As Single) As Integer
    Dim k As Integer
    For k = 0 To 3
        If x >= mPane(k).PaneX And x < mPane(k).PaneX + mPane(k).PaneW + PANE_GAP And _
           y >= mPane(k).PaneY And y < mPane(k).PaneY + mPane(k).PaneH + PANE_GAP Then
            PaneAt = k
            Exit Function
        End If
    Next k
    PaneAt = PANE_ISO
End Function

' Where pane k is in the picture, in pixels, for the remote control.
Public Sub PaneRect(ByVal k As Integer, x As Long, y As Long, w As Long, h As Long)
    LayoutPanes
    x = mPane(k).PaneX: y = mPane(k).PaneY
    w = mPane(k).PaneW: h = mPane(k).PaneH
End Sub

' Each pane fits the part. The three flat views share one scale, so a
' line in Front lines up with the same line in Top and Right.
Private Sub FitPanes()
    Dim k As Integer, z As Double
    LayoutPanes
    For k = 0 To 3
        FitView mPane(k), picView, mEdges, mEdgeCount
    Next k
    z = mPane(0).Zoom
    For k = 1 To 2
        If mPane(k).Zoom < z Then z = mPane(k).Zoom
    Next k
    For k = 0 To 2
        mPane(k).PanX = mPane(k).PanX * z / mPane(k).Zoom
        mPane(k).PanY = mPane(k).PanY * z / mPane(k).Zoom
        mPane(k).Zoom = z
    Next k
End Sub

Private Sub FitAll()
    If ViewFour Then FitPanes Else FitView mView, picView, mEdges, mEdgeCount
End Sub

' View > Four View was turned on or off. The Isometric pane and the single
' view hand over where they were looking.
Public Sub FourViewChanged()
    If DocIndex = 0 Then Exit Sub
    If ViewFour Then
        mPane(PANE_ISO).Yaw = mView.Yaw: mPane(PANE_ISO).Pitch = mView.Pitch
    Else
        mView.Yaw = mPane(PANE_ISO).Yaw: mView.Pitch = mPane(PANE_ISO).Pitch
    End If
    FitAll
    Redraw
End Sub

' The bars between the panes, raised like a splitter, and each pane's name.
Private Sub DrawPaneFrames()
    Dim w As Single, h As Single, sx As Single, sy As Single, k As Integer
    w = picView.ScaleWidth: h = picView.ScaleHeight
    sx = mPane(1).PaneW: sy = mPane(1).PaneH
    picView.Line (sx, 0)-(sx + PANE_GAP - 1, h), &HC0C0C0, BF
    picView.Line (0, sy)-(w, sy + PANE_GAP - 1), &HC0C0C0, BF
    picView.Line (sx, 0)-(sx, h), vbWhite
    picView.Line (sx + PANE_GAP - 1, 0)-(sx + PANE_GAP - 1, h), &H808080
    picView.Line (0, sy)-(w, sy), vbWhite
    picView.Line (0, sy + PANE_GAP - 1)-(w, sy + PANE_GAP - 1), &H808080
    picView.Line (sx + 1, sy + 1)-(sx + PANE_GAP - 2, sy + PANE_GAP - 2), &HC0C0C0, BF
    For k = 0 To 3
        TextAt picView, mPane(k).PaneX + 6, mPane(k).PaneY + 4, "*" & PaneName(k), &H800000
    Next k
End Sub

Private Sub FillTree()
    Dim i As Integer, n As Node, sKey As String, sParent As String
    tvwTree.Nodes.Clear
    Set n = tvwTree.Nodes.Add(, , "root", RTrim$(Docs(DocIndex).Title))
    n.Expanded = True
    tvwTree.Nodes.Add "root", tvwChild, "origin", "Origin"
    tvwTree.Nodes.Add "origin", tvwChild, , "Front Plane (XZ)"
    tvwTree.Nodes.Add "origin", tvwChild, , "Top Plane (XY)"
    tvwTree.Nodes.Add "origin", tvwChild, , "Right Plane (YZ)"
    For i = 1 To Docs(DocIndex).Count
        sKey = "f" & i
        ' Sketches hang under the feature that uses them, the way people expect.
        sParent = "root"
        Set n = tvwTree.Nodes.Add(sParent, tvwChild, sKey, FeatureName(Docs(DocIndex), i))
        If Docs(DocIndex).Features(i).Kind = FK_EXTRUDE Or Docs(DocIndex).Features(i).Kind = FK_REVOLVE Then
            MoveUnder Docs(DocIndex).Features(i).Ref, i
        End If
        If Not RefOk(Docs(DocIndex), i) Then n.Text = n.Text & " (!)"
    Next i
End Sub

' Re-adds sketch nSketch as the child of feature nFeature.
Private Sub MoveUnder(ByVal nSketch As Integer, ByVal nFeature As Integer)
    On Error Resume Next   ' a missing sketch is shown with (!) anyway
    Dim t As String
    t = tvwTree.Nodes("f" & nSketch).Text
    tvwTree.Nodes.Remove "f" & nSketch
    tvwTree.Nodes.Add "f" & nFeature, tvwChild, "f" & nSketch, t
End Sub

Private Sub FillTimeline()
    Dim i As Integer, li As ListItem
    lvwTimeline.ListItems.Clear
    For i = 1 To Docs(DocIndex).Count
        Set li = lvwTimeline.ListItems.Add(, "t" & i, CStr(i))
        li.SubItems(1) = FeatureName(Docs(DocIndex), i)
        li.SubItems(2) = KindName(Docs(DocIndex).Features(i).Kind)
        li.SubItems(3) = Describe(Docs(DocIndex), i)
        If Docs(DocIndex).Features(i).Kind = FK_FOREIGN Then
            li.SubItems(2) = RTrim$(Docs(DocIndex).Features(i).Info)
            li.SubItems(4) = "Requires SolidCraft 2000"
        ElseIf RefOk(Docs(DocIndex), i) Then
            li.SubItems(4) = "OK"
        Else
            li.SubItems(4) = "Rebuild error"
        End If
    Next i
End Sub

Public Sub Redraw()
    Dim i As Long, k As Integer, bShade As Boolean, nLines As Long, tx As Single, ty As Single
    ' shaded, unless the view is moving: then wireframe, and shade when it stops
    bShade = ViewShaded And Not mDragging And Not mSpinning And Docs(DocIndex).Count > 0
    If bShade Then
        If Not mMeshOk Then
            mTriCount = MeshDesign(Docs(DocIndex), mTris, 32)
            FaceGroups mTris, mTriCount, mFaces
            mMeshOk = True
        End If
    Else
        ShadeGen(DocIndex) = ShadeGen(DocIndex) + 1      ' stops a render in progress
        nLines = mEdgeCount
    End If
    ' the note goes top left, or under the Isometric pane's name in Four View
    tx = 6: ty = 4
    If ViewFour Then
        LayoutPanes
        picView.Cls
        For k = 0 To 3
            DrawScene mPane(k), picView, mEdges, nLines
        Next k
        DrawPaneFrames
        tx = mPane(PANE_ISO).PaneX + 6: ty = mPane(PANE_ISO).PaneY + 20
    Else
        DrawScene mView, picView, mEdges, nLines
    End If
    If bShade Then
        If ViewFour Then
            For k = 0 To 3
                If Not ShadePane(mPane(k), PaneName(k) & " view") Then Exit Sub
            Next k
        Else
            If Not ShadePane(mView, "") Then Exit Sub
        End If
        TextAt picView, tx, ty, "Shaded, " & mTriCount & " triangles", &H404040
    ElseIf Docs(DocIndex).Count = 0 Then
        TextAt picView, tx, ty, "Empty part. Sketch a rectangle (R) or a circle (C) to begin.", &H404040
    Else
        TextAt picView, tx, ty, mEdgeCount & " edges", &H404040
    End If
    picView.Refresh
End Sub

' One view, shaded. False if something else wanted the picture first.
Private Function ShadePane(v As TView, ByVal sName As String) As Boolean
    Dim i As Long
    If Not RenderShaded(DocIndex, v, picView, mTris, mTriCount, mFaces, sName) Then Exit Function
    ' sketches nothing is built on yet, drawn over the top
    For i = 0 To mEdgeCount - 1
        If mEdges(i).Color = COL_SKETCH Or mEdges(i).Color = COL_AXIS Then DrawEdge v, picView, mEdges(i)
    Next i
    ShadePane = True
End Function

Public Sub ViewIso()
    If ViewFour Then
        ResetView mPane(PANE_ISO)
        FitPanes
    Else
        ResetView mView
        FitView mView, picView, mEdges, mEdgeCount
    End If
    Redraw
    frmMain.SetStatus "Isometric view."
End Sub

Public Sub ZoomFit()
    FitAll
    Redraw
End Sub

Public Property Get ViewPicture() As PictureBox
    Set ViewPicture = picView
End Property

Public Sub Regen()
    If Not SolverConverges(mRegenTries) Then
        frmMain.SetStatus "Regenerate: the solver did not converge (attempt " & mRegenTries & ")."
        Exit Sub
    End If
    RefreshAll False
    frmMain.SetStatus "Regenerated " & Docs(DocIndex).Count & " features, " & mEdgeCount & " edges."
End Sub

Private Sub Form_Activate()
    frmMain.SetFps ""
    RepaintHeaders lvwTimeline
End Sub

Private Sub Form_Resize()
    Dim w As Single, h As Single, treeW As Single, tlH As Single
    If WindowState = vbMinimized Then Exit Sub
    w = ScaleWidth: h = ScaleHeight
    treeW = 2400: tlH = 1740
    If w < treeW + 600 Or h < tlH + 600 Then Exit Sub
    tvwTree.Move 0, 0, treeW, h - tlH - GAP
    picView.Move treeW + GAP, 0, w - treeW - GAP, h - tlH - GAP
    lvwTimeline.Move 0, h - tlH, w, tlH
    Me.Refresh               ' the gaps between them, which ReactOS leaves as they were
    ColumnTitles
    If DocIndex <> 0 Then Redraw
End Sub

' Asks before closing a part with unsaved changes, also when the whole
' program is closing: Cancel here stops the exit.
Private Sub Form_QueryUnload(Cancel As Integer, UnloadMode As Integer)
    If DocIndex = 0 Then Exit Sub
    If DocDirty(DocIndex) Then
        Select Case MsgBox("Save changes to " & RTrim$(Docs(DocIndex).Title) & "?", vbQuestion Or vbYesNoCancel, App.Title)
        Case vbYes
            RunCommand "Save"
            If DocDirty(DocIndex) Then Cancel = 1
        Case vbCancel
            Cancel = 1
        End Select
    End If
End Sub

Private Sub Form_Unload(Cancel As Integer)
    ShadeGen(DocIndex) = ShadeGen(DocIndex) + 1    ' a render of this part stops
    FreeDocSlot DocIndex
    DocIndex = 0
End Sub

' Single-key shortcuts. Ctrl+N/O/S/Z and F1/F5 live on the menus.
Private Sub Form_KeyDown(KeyCode As Integer, Shift As Integer)
    Dim sCmd As String
    If KonamiKey(KeyCode) Then
        KeyCode = 0
        Exit Sub
    End If
    If Shift <> 0 Then Exit Sub
    Select Case KeyCode
    Case vbKeyR: sCmd = "SketchRect"
    Case vbKeyC: sCmd = "SketchCircle"
    Case vbKeyE: sCmd = "Extrude"
    Case vbKeyV: sCmd = "Revolve"
    Case vbKeyH: sCmd = "Hole"
    Case vbKeyI: sCmd = "ViewIso"
    Case vbKeyF: sCmd = "ZoomFit"
    Case vbKeyS: sCmd = "Shaded"
    Case vbKeyDelete: sCmd = "Delete"
    Case vbKeyReturn: sCmd = "Edit"
    Case vbKeyAdd, 187: ZoomBy 1.25: KeyCode = 0
    Case vbKeySubtract, 189: ZoomBy 0.8: KeyCode = 0
    End Select
    If Len(sCmd) > 0 Then
        KeyCode = 0
        RunCommand sCmd
    End If
End Sub

' Up, up, down, down, left, right, left, right, B, A. Returns True when it completes.
Private Function KonamiKey(ByVal KeyCode As Integer) As Boolean
    Dim seq As Variant
    seq = Array(vbKeyUp, vbKeyUp, vbKeyDown, vbKeyDown, vbKeyLeft, vbKeyRight, vbKeyLeft, vbKeyRight, vbKeyB, vbKeyA)
    If KeyCode = seq(mKonami) Then
        mKonami = mKonami + 1
        If mKonami > UBound(seq) Then
            mKonami = 0
            KonamiSpin
            KonamiKey = True
        End If
    ElseIf KeyCode = seq(0) Then
        mKonami = 1
    Else
        mKonami = 0
    End If
End Function

' Three seconds of full-speed spin. The frame counter is decorative.
Private Sub KonamiSpin()
    If ViewFour Then Spin mPane(PANE_ISO) Else Spin mView
End Sub

Private Sub Spin(v As TView)
    Dim t As Single, y0 As Double
    t = Timer
    y0 = v.Yaw
    mSpinning = True
    frmMain.SetFps "60 fps (lying)"
    frmMain.SetStatus "Cheat activated. Full speed for three seconds."
    Do While Timer - t < 3 And Timer >= t
        v.Yaw = y0 + (Timer - t) * 240
        Redraw
        DoEvents
    Loop
    v.Yaw = y0
    mSpinning = False
    Redraw
    frmMain.SetFps "60 fps (lying)"
End Sub

' In Four View every pane zooms, so the flat views keep one scale.
Private Sub ZoomBy(ByVal k As Double)
    Dim i As Integer
    If ViewFour Then
        For i = 0 To 3
            ZoomView mPane(i), k
        Next i
    Else
        ZoomView mView, k
    End If
    Redraw
End Sub

Private Sub ZoomView(v As TView, ByVal k As Double)
    v.Zoom = v.Zoom * k
    v.PanX = v.PanX * k
    v.PanY = v.PanY * k
End Sub

' ---- Orbit: left drag. Pan: right drag. ----
' In Four View the drag moves the pane it started in, and only the
' Isometric pane orbits: the flat views stay square to the part, and pan.

Private Sub picView_MouseDown(Button As Integer, Shift As Integer, X As Single, Y As Single)
    mDragging = True
    mDragButton = Button
    mDragX = X: mDragY = Y
    mMoved = False
    mFrames = 0: mFrameStart = Timer
    If ViewFour Then
        mActive = PaneAt(X, Y)
        If mActive <> PANE_ISO And Button = vbLeftButton Then
            frmMain.SetStatus "The " & PaneName(mActive) & " view stays square to the part, so dragging pans it. Orbit in the Isometric view."
        End If
    End If
End Sub

Private Sub DragView(v As TView, ByVal bOrbit As Boolean, ByVal dx As Single, ByVal dy As Single)
    If bOrbit Then
        v.Yaw = v.Yaw + dx * 0.5
        v.Pitch = v.Pitch + dy * 0.5
        If v.Pitch > 90 Then v.Pitch = 90
        If v.Pitch < -90 Then v.Pitch = -90
    Else
        v.PanX = v.PanX + dx
        v.PanY = v.PanY + dy
    End If
End Sub

Private Sub picView_MouseMove(Button As Integer, Shift As Integer, X As Single, Y As Single)
    Dim el As Single
    If Not mDragging Then Exit Sub
    If ViewFour Then
        DragView mPane(mActive), mDragButton = vbLeftButton And mActive = PANE_ISO, X - mDragX, Y - mDragY
    Else
        DragView mView, mDragButton = vbLeftButton, X - mDragX, Y - mDragY
    End If
    If X <> mDragX Or Y <> mDragY Then mMoved = True
    mDragX = X: mDragY = Y
    ' Turbo caps orbit at 4 fps; the mouse keeps going, the picture catches up
    If Timer - mLastDraw < OrbitFrameInterval() And Timer >= mLastDraw Then Exit Sub
    mLastDraw = Timer
    Redraw
    mFrames = mFrames + 1
    el = Timer - mFrameStart
    If el > 0.5 Then
        If Turbo Then
            frmMain.SetFps Format$(mFrames / el, "0") & " fps (Turbo)"
            frmMain.SetStatus "Orbit is limited to 4 fps while Turbo is on."
        Else
            frmMain.SetFps Format$(mFrames / el, "0") & " fps"
        End If
        mFrames = 0: mFrameStart = Timer
    End If
End Sub

Private Sub picView_MouseUp(Button As Integer, Shift As Integer, X As Single, Y As Single)
    mDragging = False
    ' the last position, in case Turbo skipped it; shaded again if it moved
    If mMoved Or Not ViewShaded Then Redraw
End Sub

' The feature selected in the tree or the timeline, whichever was used last. 0 if none.
Public Function SelectedFeature() As Integer
    SelectedFeature = mSelected
End Function

Private Sub tvwTree_DblClick()
    If mSelected > 0 Then EditFeature Me, mSelected
End Sub

Private Sub lvwTimeline_ItemClick(ByVal Item As MSComctlLib.ListItem)
    mSelected = Val(Mid$(Item.Key, 2))
    frmMain.SetStatus FeatureName(Docs(DocIndex), mSelected) & ": " & Describe(Docs(DocIndex), mSelected)
End Sub

Private Sub lvwTimeline_DblClick()
    If mSelected > 0 Then EditFeature Me, mSelected
End Sub

Private Sub tvwTree_NodeClick(ByVal Node As MSComctlLib.Node)
    Dim i As Integer
    If Left$(Node.Key, 1) <> "f" Then
        mSelected = 0
        Exit Sub
    End If
    i = Val(Mid$(Node.Key, 2))
    mSelected = i
    If i >= 1 And i <= lvwTimeline.ListItems.Count Then
        lvwTimeline.ListItems(i).Selected = True
        lvwTimeline.ListItems(i).EnsureVisible
        frmMain.SetStatus FeatureName(Docs(DocIndex), i) & ": " & Describe(Docs(DocIndex), i)
    End If
End Sub

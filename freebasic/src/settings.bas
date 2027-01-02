' settings.bas - what SolidCraft 98 remembers, and where parts go.
'
' Settings are a small text file, ~/.config/solidcraft98/settings.ini (or
' under XDG_CONFIG_HOME): the window's size and place, and the folder used
' last. Lines it doesn't know are kept, so an older version loses nothing.
'
' Parts go to "SolidCraft 98" in the documents folder. The first start makes
' that folder and copies the samples into it, because the ones that came
' with the program may be in a place nobody can write to.

Extern "C"
Declare Function sys_write Alias "write" (ByVal fd As Long, ByVal buf As Any Ptr, ByVal n As UInteger) As Integer
End Extern

Const PARTS_FOLDER = "SolidCraft 98"

Dim Shared SetLines() As String
Dim Shared SetCount As Long
Dim Shared SamplesCopied As Long           ' how many this start put in the parts folder

' Plain text on standard output, for --version and --help.
Sub SayOut(ByRef t As String)
    Dim As String s = t & Chr(10)
    sys_write 1, StrPtr(s), Len(s)
End Sub

' Makes a folder and the ones above it. True if it's there afterwards.
Function MakeDirs(ByRef p As String) As Boolean
    If IsDir(p) Then Return True
    If Not MakeDirs(ParentDir(p)) Then Return False
    Return MkDir(p) = 0
End Function

' ---- the settings file ----

Function ConfigHome() As String
    Dim As String c = Environ("XDG_CONFIG_HOME")
    If Left(c, 1) <> "/" Then c = JoinPath(HomeDir(), ".config")
    Return c
End Function

Function SettingsPath() As String
    Return JoinPath(JoinPath(ConfigHome(), "solidcraft98"), "settings.ini")
End Function

Sub LoadSettings()
    Dim As Long fh = FreeFile
    Dim As String l
    SetCount = 0
    ReDim SetLines(0 To 31)
    If Not IsFile(SettingsPath()) Then Exit Sub
    If Open(SettingsPath() For Input As #fh) <> 0 Then Exit Sub
    Do Until EOF(fh)
        Line Input #fh, l
        If SetCount > UBound(SetLines) Then ReDim Preserve SetLines(0 To SetCount * 2)
        SetLines(SetCount) = l: SetCount += 1
    Loop
    Close #fh
End Sub

Function Setting(ByRef key As String) As String
    Dim i As Long
    For i = 0 To SetCount - 1
        If Left(SetLines(i), Len(key) + 1) = key & "=" Then Return Mid(SetLines(i), Len(key) + 2)
    Next
    Return ""
End Function

' Returns True if that changed anything.
Function PutSetting(ByRef key As String, ByRef v As String) As Boolean
    Dim i As Long
    For i = 0 To SetCount - 1
        If Left(SetLines(i), Len(key) + 1) = key & "=" Then
            If SetLines(i) = key & "=" & v Then Return False
            SetLines(i) = key & "=" & v
            Return True
        End If
    Next
    If SetCount > UBound(SetLines) Then ReDim Preserve SetLines(0 To SetCount * 2)
    SetLines(SetCount) = key & "=" & v: SetCount += 1
    Return True
End Function

' Written beside the old file and then put in its place, so a power cut
' leaves one or the other. Not being able to remember is no reason to stop.
Sub SaveSettings()
    Dim As String f = SettingsPath()
    Dim As Long fh, i
    If Not MakeDirs(ParentDir(f)) Then Exit Sub
    fh = FreeFile
    If Open(f & ".new" For Output As #fh) <> 0 Then Exit Sub
    For i = 0 To SetCount - 1
        Print #fh, SetLines(i)
    Next
    Close #fh
    If Name(f & ".new", f) <> 0 Then Kill f & ".new"
End Sub

' ---- folders ----

' The documents folder by its name in the user's own language, as the
' desktop keeps it in user-dirs.dirs.
Function DocumentsDir() As String
    Dim As String l, r, f = JoinPath(ConfigHome(), "user-dirs.dirs")
    Dim As Long fh = FreeFile
    If IsFile(f) AndAlso Open(f For Input As #fh) = 0 Then
        Do Until EOF(fh)
            Line Input #fh, l
            l = Trim(l)
            If Left(l, 19) = "XDG_DOCUMENTS_DIR=""" Then r = Mid(l, 20, InStrRev(l, """") - 20)
        Loop
        Close #fh
    End If
    If Left(r, 5) = "$HOME" Then r = HomeDir() & Mid(r, 6)
    Do While Len(r) > 1 And Right(r, 1) = "/"
        r = Left(r, Len(r) - 1)
    Loop
    If Left(r, 1) <> "/" Then r = JoinPath(HomeDir(), "Documents")
    Return r
End Function

Function PartsDir() As String
    Return JoinPath(DocumentsDir(), PARTS_FOLDER)
End Function

' The samples that came with the program: beside it in the .tar.gz, in
' share/ in the .deb and the AppImage. "" if there are none.
Function SamplesDir() As String
    Dim As String p = JoinPath(ExePath(), "Samples")
    If IsDir(p) Then Return p
    p = JoinPath(ParentDir(ExePath()), "share/solidcraft98/samples")
    If IsDir(p) Then Return p
    Return ""
End Function

' Makes the parts folder, with the samples in it. False if it can't be made.
Function MakePartsDir() As Boolean
    Dim As String src = SamplesDir(), dst = PartsDir(), n
    Dim As String names(0 To 63)
    Dim As Long i, k
    If Not MakeDirs(dst) Then Return False
    If Len(src) = 0 Then Return True
    n = Dir(JoinPath(src, "*"), fbNormal Or fbReadOnly Or fbArchive)
    Do While Len(n) > 0 And k <= 63
        names(k) = n: k += 1
        n = Dir()
    Loop
    For i = 0 To k - 1
        If FileCopy(JoinPath(src, names(i)), JoinPath(dst, names(i))) = 0 Then SamplesCopied += 1
    Next
    LogLine "samples: copied " & SamplesCopied & " to " & dst
    Return True
End Function

' Where Open and Save start when no folder has been chosen: the parts
' folder, made if it has to be. A bare program with no samples beside it
' uses the documents folder, or failing that the home folder.
Function DefaultDir() As String
    If IsDir(PartsDir()) Then Return PartsDir()
    If Len(SamplesDir()) > 0 Then
        If MakePartsDir() Then Return PartsDir()
        LogLine "can't make " & PartsDir()
    End If
    If IsDir(DocumentsDir()) Then Return DocumentsDir()
    Return HomeDir()
End Function

' A path for a message: too long for the window, and it's the end that stays.
Function ShownPath(ByRef p As String) As String
    Dim As Long room = ScrW - 140, k = 1
    If TextW(p) <= room Then Return p
    Do While k < Len(p) And TextW("..." & Mid(p, k)) > room
        k += 1
    Loop
    Return "..." & Mid(p, k)
End Function

' The folder a file dialog starts in goes into FileDir. If the one used last
' is gone, says which one, and offers the parts folder. False: they said no.
Function FindStartDir(ByRef sTitle As String) As Boolean
    If Len(FileDir) = 0 Then FileDir = Setting("folder")
    If Len(FileDir) = 0 Or FileDir = PartsDir() Then FileDir = DefaultDir()
    If IsDir(FileDir) Then Return True
    Dim As String other = IIf(Len(SamplesDir()) > 0, PartsDir(), DocumentsDir())
    If MsgBox("The folder" & Chr(10) & ShownPath(FileDir) & Chr(10) & "is missing." & Chr(10) & Chr(10) & _
        "Use this folder instead?" & Chr(10) & ShownPath(other), MB_YESNO Or MB_EXCLAMATION, sTitle) <> IDYES Then Return False
    FileDir = DefaultDir()
    Return True
End Function

Sub RememberDir()
    If PutSetting("folder", FileDir) Then SaveSettings
End Sub

' "Part1", or "Part1 (2)" if the folder has a Part1 already, so that saving
' a new part by pressing Enter never offers to replace an old one.
Function FreeName(ByRef sDir As String, ByRef sName As String, ByRef sExt As String) As String
    Dim As Long n = 1
    Dim As String r = sName
    Do While IsFile(JoinPath(sDir, r & "." & sExt))
        n += 1
        r = sName & " (" & n & ")"
    Loop
    Return r
End Function

' Why sPath couldn't be written, in VB's words and then in plain ones.
Function WriteProblem(ByRef sPath As String) As String
    Dim As String d = ParentDir(sPath)
    If Not IsDir(d) Then Return "Run-time error '76': Path not found" & Chr(10) & Chr(10) & "The folder" & Chr(10) & ShownPath(d) & Chr(10) & "is missing."
    Return "Run-time error '75': Path/File access error" & Chr(10) & Chr(10) & "This file can't be written:" & Chr(10) & ShownPath(sPath)
End Function

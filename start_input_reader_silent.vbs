' start_input_reader_silent.vbs
' Menjalankan server.js langsung via node.exe TANPA jendela CMD.
' Taruh file ini (atau shortcut-nya) di folder Startup Windows supaya
' input reader otomatis jalan diam-diam setiap kali Windows nyala.
'
' Berbeda dari versi sebelumnya: TIDAK memanggil start_input_reader.bat,
' langsung memanggil node.exe untuk menghindari proses CMD perantara
' yang bisa memutus proses node saat session ditutup.

Set objShell = CreateObject("WScript.Shell")
Set objFSO = CreateObject("Scripting.FileSystemObject")

projectDir = "Z:\C. Alternate\Input-overlay"

nodeExe = ""
If objFSO.FileExists(objShell.ExpandEnvironmentStrings("%ProgramFiles%") & "\nodejs\node.exe") Then
    nodeExe = objShell.ExpandEnvironmentStrings("%ProgramFiles%") & "\nodejs\node.exe"
ElseIf objFSO.FileExists(objShell.ExpandEnvironmentStrings("%ProgramFiles(x86)%") & "\nodejs\node.exe") Then
    nodeExe = objShell.ExpandEnvironmentStrings("%ProgramFiles(x86)%") & "\nodejs\node.exe"
Else
    nodeExe = "node.exe"
End If

cmdFinal = "cmd /c ""cd /d """ & projectDir & """ && """ & nodeExe & """ server.js"""
objShell.Run cmdFinal, 0, False

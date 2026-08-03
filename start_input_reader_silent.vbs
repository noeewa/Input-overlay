' start_input_reader_silent.vbs
' Menjalankan server.js langsung via node.exe TANPA jendela CMD.
' Taruh file ini (atau shortcut-nya) di folder Startup Windows supaya
' input reader otomatis jalan diam-diam setiap kali Windows nyala.
'
' Sudah fully-detached sejak awal karena objShell.Run dipanggil dengan
' window style 0 (hidden) dan intWaitOnReturn = False.
'
' CATATAN PENTING soal privilege:
' Proses lewat folder Startup berjalan dengan hak USER BIASA, bukan
' Administrator. Jika uiohook-napi di PC ini butuh hak admin supaya
' input capture bekerja, folder Startup TIDAK CUKUP - gunakan Task
' Scheduler dengan trigger "At log on" dan centang opsi
' "Run with highest privileges" supaya proses otomatis elevated tanpa
' prompt UAC setiap boot. Lihat Documentation/BACKGROUND_PROCESS.md.

Set objShell = CreateObject("WScript.Shell")
Set objFSO = CreateObject("Scripting.FileSystemObject")

' Deteksi folder project secara otomatis dari lokasi file .vbs ini,
' tidak hardcoded, supaya tetap berfungsi walau project dipindah.
projectDir = objFSO.GetParentFolderName(WScript.ScriptFullName)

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

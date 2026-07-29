' start_input_reader_silent.vbs
' Menjalankan start_input_reader.bat TANPA menampilkan jendela CMD.
' Taruh file ini (atau shortcut-nya) di folder Startup Windows supaya
' input reader otomatis jalan diam-diam setiap kali Windows nyala.

Set objShell = CreateObject("WScript.Shell")
objShell.Run "cmd /c ""Z:\C. Alternate\Input-overlay\start_input_reader.bat""", 0, False

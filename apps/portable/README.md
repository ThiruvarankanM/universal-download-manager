# UDM desktop preview

The GitHub Actions workflow builds Windows x64 and Linux x64 packages on native runners. The Linux ARM64 build was tested on Debian in a virtual machine. Use a test folder and public HTTP(S) links. The app needs Python 3 with Tk. Extract both files to the same directory.

- Windows with Python and Tcl/Tk installed — run `py -3 UDM.pyw`.
- Linux x64 or ARM64 with python3-tk and a graphical session — run `python3 UDM.pyw`.
- The engine can also run alone with `udm get URL OUTPUT [SHA256]` using its full path.

Use Save link as to choose a new filename. Keep the window open during transfers. The profile lives under LOCALAPPDATA/UDM on Windows or XDG_DATA_HOME/UDM (normally ~/.local/share/UDM) on Linux. Source links are encrypted with a key in that directory. Protect the directory. OS credential vaults, media tools and browser connectors are absent from this preview.

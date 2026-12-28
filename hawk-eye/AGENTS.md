# Hawk Eye
This project was built to keep a Windows session from locking due to inactivity. It simulates an F15 keypress at intervals while its terminal is open. Closing the terminal stops the keypresses and lets normal idle timing resume.

- `Hawk Eye` contains the terminal-based PowerShell script and launcher.
- `KeepUnlocked` contains the Rust implementation of the same idea.


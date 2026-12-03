# KB-007 · OneDrive is not syncing

**For:** all staff · **Applies to:** OneDrive on Windows ·
**Last reviewed:** 1 Dec 2026

OneDrive keeps your Desktop, Documents and Pictures folders backed up and
available on any device. The cloud icon near the clock shows its status.

## What the icon means

| Icon | Meaning | What to do |
| --- | --- | --- |
| Blue cloud, no badge | Up to date | Nothing |
| Circling arrows | Syncing | Wait; large files take time |
| Pause symbol | Paused | Select the icon > **Settings** (gear) > **Resume syncing** |
| Grey cloud | Signed out | Select it and sign in with your work account |
| Red circle with X | A file or folder cannot sync | See "Problem files" below |
| No cloud icon | OneDrive is not running | Start > type **OneDrive** > open it |

## Problem files

Select the OneDrive icon. Files with problems are listed at the top with the
reason. The usual ones:

- **File name contains characters that are not allowed**: remove
  `" * : < > ? / \ |` from the name, or a leading/trailing space.
- **Path too long**: the full path (folders plus file name) is too long.
  Move the file to a folder nearer the top or shorten folder names.
- **File is open in another program**: close it; it will sync.
- **Not enough space**: free space on the laptop, or right-click large
  folders and choose **Free up space** (they stay in the cloud and download
  when opened).

## Reset OneDrive (safe: no files are deleted)

If the icon shows no error but files are not updating:

1. Press **Windows key + R**.
2. Paste the following and press **Enter**:
   `%localappdata%\Microsoft\OneDrive\onedrive.exe /reset`
3. Wait two minutes. If the cloud icon does not come back, start OneDrive
   from the Start menu.

OneDrive then checks every file again; this can take a while for large
folders.

## Contact us if

- the same file keeps failing after you fixed the name or path;
- you see "Your OneDrive storage is full";
- files you expected are missing (we can restore deleted files for 93 days).

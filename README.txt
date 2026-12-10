================================================================================
                         BHAVIN TOOL PRO V3.0.3
                 YOUR ALL-IN-ONE WINDOWS UTILITY TOOLKIT
================================================================================

BHAVIN TOOL PRO is a PowerShell-based Windows utility application designed
to simplify software installation, Windows configuration, system maintenance,
troubleshooting, and Windows Update management.

It provides a centralized graphical dashboard to access useful Windows tools
and perform common system management operations.

--------------------------------------------------------------------------------
1. WHAT'S NEW IN v3.0.3
--------------------------------------------------------------------------------

EXPANDED APPLICATION CATALOG (INSTALL TAB):
  Browsers & Communications:
    - Opera Browser (Opera.Opera)

  Microsoft Tools:
    - Visual Studio Code (Microsoft.VisualStudioCode)

  Utilities:
    - Adobe Acrobat Reader 64-bit (Adobe.Acrobat.Reader.64-bit)
    - Format Factory (FreeTime.FormatFactory)
    - Master Download Manager / Download Master (WestByte.DownloadMaster)
    - AB Download Manager (amir1376.ABDownloadManager)

LAUNCHER & EXECUTABLE NOTES:
  - Updated PowerShell dashboard script and BAT launcher with the expanded
    application catalog.
  - Note on EXE: If you are using an uncompiled v3.0.3 reference EXE, launch
    via the BAT file or PowerShell script to access the new v3.0.3 catalog,
    or compile a matching v3.0.3 EXE using PS2EXE (see BUILD-UPDATED-EXE.txt).

--------------------------------------------------------------------------------
2. SYSTEM REQUIREMENTS
--------------------------------------------------------------------------------

Operating System:
  - Windows 10
  - Windows 11

Required Components:
  - Windows PowerShell 5.1 (included with Windows)
  - Windows Package Manager (winget) for supported app installations
  - Internet connection for downloading and installing applications

Permissions:
  - Administrator approval is required for system-wide installations and
    certain Windows configuration and maintenance operations.
--------------------------------------------------------------------------------
3. DOWNLOAD & INSTALLATION
--------------------------------------------------------------------------------

Download the latest version from the official GitHub Releases page.

GitHub Releases:
  https://github.com/bhavinrichmins/BHAVIN-TOOL-PRO

You can download the EXE or ZIP package, depending on the available release.

ZIP INSTALLATION:

  STEP 1: Download
    Download the latest ZIP package from GitHub Releases.

  STEP 2: Extract
    Extract the complete ZIP package into a normal folder.

    IMPORTANT:
    Do not run the application directly from inside the ZIP archive.

  STEP 3: Launch
    Open the extracted folder and double-click:

    START-BHAVIN-TOOL-PRO.bat

  STEP 4: Administrator Permission
    Approve the Windows User Account Control (UAC) prompt when required.

  STEP 5: Start Using
    Once the dashboard opens, navigate to the required section.

  STEP 6: Install Applications
    - Open the Install section.
    - Click the application cards to select applications.
    - Review your selections.
    - Click "Install Selected".
    - A separate PowerShell console displays installation progress.
    - Keep the console open until the installation process finishes.

--------------------------------------------------------------------------------
3. APPLICATION INSTALLATION NOTES
--------------------------------------------------------------------------------

BHAVIN TOOL PRO uses Windows Package Manager (winget) wherever supported.

IMPORTANT INFORMATION:

  1. WINGET AVAILABILITY
     If winget is missing or not working, navigate to:

     Fixes > Reinstall Winget

     After reinstalling, reopen the dashboard.

--------------------------------------------------------------------------------
3. APPLICATION INSTALLATION NOTES
--------------------------------------------------------------------------------

BHAVIN TOOL PRO uses Windows Package Manager (winget) wherever supported.

IMPORTANT INFORMATION:

  1. WINGET AVAILABILITY
     If winget is missing or not working, navigate to:
     Fixes > Reinstall Winget
     After reinstalling, reopen the dashboard.

  2. MICROSOFT STORE APPLICATIONS
     Some Microsoft Store applications may require:
     - Microsoft Store sign-in.
     - Additional installation confirmation.
     - Microsoft Store services to be available.

  3. NODE.JS INSTALLATION
     Node.js MSI installations replace the currently active major version.
     For managing multiple Node.js versions side by side, use NVM for Windows.

  4. NODE.JS UNINSTALLATION
     Complete Node.js uninstallation through:
     Windows Settings > Apps > Installed Apps

  5. INTERNET CONNECTION
     Application downloads and installations require an active internet
     connection and may take several minutes depending on the application
     size and network speed.

  6. INSTALLATION FAILURES
     Some installations may fail because of network problems, unavailable
     packages, existing installations, permissions, or installer errors.
     Review the PowerShell console output for additional information.

--------------------------------------------------------------------------------
4. FEATURES
--------------------------------------------------------------------------------

APPLICATION MANAGEMENT
  - Install selected applications.
  - Centralized application selection.
  - Supported installations through winget.

WINDOWS CONFIGURATION
  - Windows feature management.
  - System configuration utilities.
  - Supported Windows customization options.

SYSTEM MAINTENANCE & REPAIR
  - Windows repair utilities.
  - Troubleshooting tools.
  - Network repair options.
  - System maintenance functions.

WINDOWS UPDATE MANAGEMENT
  - Windows Update management.
  - Supported update configuration options.
  - Update profile management.

FIXES & UTILITIES
  - Winget repair and reinstall options.
  - Access to additional Windows utilities.

NOTE:
  Feature availability depends on the application version and the Windows
  environment. Not every operation is supported on every system.

--------------------------------------------------------------------------------
5. SAFETY & IMPORTANT WARNINGS
--------------------------------------------------------------------------------

PLEASE READ BEFORE USING THE APPLICATION.

BHAVIN TOOL PRO includes operations that can modify Windows system settings,
registry entries, network configuration, Windows features, and update behavior.

Follow these precautions:

  - Review all selected applications before installation.
  - Understand each configuration option before applying it.
  - Create a Windows System Restore Point before advanced modifications.
  - Back up important files and system data.
  - Do not interrupt installations or repair operations unnecessarily.
  - Use administrator permissions only when required.

WARNING: DISABLE UPDATES PROFILE

The Disable Updates profile is intentionally risky.

Disabling Windows Updates may prevent important security patches, bug fixes,
and system improvements from being installed.

Use this option only if you understand the potential consequences.

The developer recommends keeping Windows security updates enabled.

--------------------------------------------------------------------------------
6. TECHNICAL INFORMATION
--------------------------------------------------------------------------------
Application Name : BHAVIN TOOL PRO
Version          : 3.0.3
Platform         : Windows 10 / Windows 11
Interface        : Windows Presentation Foundation (WPF)
Backend          : Windows PowerShell 5.1
Package Manager  : Windows Package Manager (winget)
Launcher         : Windows Batch Script (.bat)

APPLICATION TYPE:
This package is a PowerShell-based Windows application.

The dashboard is not a compiled standalone EXE application. Any EXE provided
as a launcher or package should not be considered a replacement for the
PowerShell application files and required resources.
Keep the complete application folder together when running the application.

RECOMMENDED FIRST TEST:

  1. Launch BHAVIN TOOL PRO.
  2. Open the Install section.
  3. Select a small, noncritical application such as 7-Zip.
  4. Click Install Selected.
  5. Verify that the application installs successfully.
  6. Check the PowerShell output for errors.

Do not assume every feature has been successfully tested on every Windows
configuration.

--------------------------------------------------------------------------------
8. TROUBLESHOOTING
--------------------------------------------------------------------------------

PROBLEM: Dashboard does not open.
SOLUTION:
  - Make sure the complete application folder has been extracted.
  - Check that the required PowerShell files are present.
  - Run START-BHAVIN-TOOL-PRO.bat again.

PROBLEM: Winget is not available.
SOLUTION:
  - Open Fixes.
  - Select Reinstall Winget.
  - Reopen the dashboard.

PROBLEM: Application installation fails.
SOLUTION:
  - Check your internet connection.
  - Verify winget availability.
  - Check administrator permissions.
  - Review the PowerShell console output.

PROBLEM: Windows configuration operation fails.
SOLUTION:
  - Verify administrator permissions.
  - Check Windows compatibility.
  - Review any displayed error messages.

--------------------------------------------------------------------------------
9. BUG REPORTS & SUPPORT
--------------------------------------------------------------------------------

Found a bug or have a suggestion?
Your feedback is welcome!
GitHub Issues:
  https://github.com/bhavinrichmins/BHAVIN-TOOL-PRO/issues

When reporting a problem, please include:

  - Windows version.
  - BHAVIN TOOL PRO version.
  - Description of the issue.
  - Steps to reproduce the problem.
  - Screenshot or error message, if available.

Please do not include passwords, license keys, or other sensitive information
in bug reports.

--------------------------------------------------------------------------------
10. DISCLAIMER
--------------------------------------------------------------------------------

BHAVIN TOOL PRO is provided "AS IS", without any express or implied warranty.

The developer is not responsible for:

  - Unexpected Windows configuration changes.
  - Software installation or uninstallation problems.
  - Data loss or system instability.
  - Network or Windows Update issues.
  - Problems caused by third-party applications or services.

Use this application at your own risk.

Always maintain a backup before performing advanced system operations.

--------------------------------------------------------------------------------
                         PROJECT INFORMATION
--------------------------------------------------------------------------------

Project Name : BHAVIN TOOL PRO
Version      : 3.0.3
Developer    : Bhavin Patel
Platform     : Windows 10 / Windows 11
Technology   : PowerShell + WPF + winget

--------------------------------------------------------------------------------
                   DEVELOPED WITH ❤️ BY BHAVIN PATEL
--------------------------------------------------------------------------------

              BHAVIN TOOL PRO V3.0
          SIMPLIFY WINDOWS. MANAGE SMARTER.

                  THANK YOU FOR USING
                    BHAVIN TOOL PRO!

================================================================================

BHAVIN TOOL PRO v3.0
====================

REQUIREMENTS
- Windows 10 or Windows 11
- Windows PowerShell 5.1 (included with Windows)
- Internet connection for installing/updating apps
- Administrator approval for system-wide installs and Windows configuration

START
1. Extract the complete folder to a normal folder (do not run from inside the ZIP).
2. Double-click START-BHAVIN-TOOL-PRO.bat.
3. Approve the Windows UAC administrator prompt.
4. Open Install, click app cards to select them, then choose Install Selected.
5. A separate PowerShell console shows the install output. Keep it open until finished.

INSTALL NOTES
- Apps are installed through Windows Package Manager (winget) where available.
- If winget is missing, use Fixes > Reinstall Winget, then reopen the dashboard.
- Some Microsoft Store apps require a Microsoft Store sign-in or additional confirmation.
- Node.js MSI installs replace the active major version; use NVM for Windows for side-by-side versions.
- Uninstalling Node.js must be completed from Windows Settings > Apps.
- App installations require an internet connection and may take time.

SAFETY
- Review every selected app before clicking Install Selected.
- Windows feature, network repair, registry, and update controls change system-wide settings.
- Create a restore point or backup before using advanced repair/configuration functions.
- The Disable Updates profile is intentionally risky and can prevent security patches.
- This package is a PowerShell application, not a compiled EXE.

VALIDATION
The script was reviewed and corrected for install command construction, package failure reporting,
Node.js MSI exit-code handling, winget discovery, and the feature-toggle Boolean argument.
A live Windows installation test was not possible in this environment; test a small, noncritical
selection (for example 7-Zip) on the target PC before using bulk installs.



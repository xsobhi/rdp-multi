# rdp-multi

Enable concurrent Remote Desktop sessions on **Windows 11 Pro** (and other client editions that normally allow only one interactive RDP session at a time).

Windows client editions cap Remote Desktop at a single session. The limit lives in one conditional jump inside the Remote Desktop service, `termsrv.dll` — `CDefPolicy::Query` returns an "in use" error when the active-session count equals the max. `rdp-multi.ps1` flips that `jne` to a `jmp` so the check never trips, letting two or more different users hold live sessions simultaneously.

## What it does

- Reads `C:\Windows\System32\termsrv.dll`, finds the single `cmp` + `jne` pattern in `CDefPolicy::Query`, and patches the one jump byte (`0x75` → `0xEB`).
- Backs up the original DLL to `C:\ProgramData\PabbelLock\termsrv-<version>.dll.bak` before touching it.
- Stops `TermService`, writes the file (taking ownership, then restoring it to `TrustedInstaller`), and restarts the service.
- Idempotent: re-running detects an already-patched DLL and exits. If the byte pattern isn't found exactly once (a Windows build it doesn't recognise), it refuses to patch and logs why — so a future cumulative update can't get silently mis-patched.
- Logs every run to `C:\ProgramData\PabbelLock\rdp-multi.log`.

Windows Update replaces `termsrv.dll`, which restores the limit. Register the script as a SYSTEM task at startup so it re-applies after updates:

```powershell
$a = New-ScheduledTaskAction -Execute powershell.exe -Argument "-NoProfile -ExecutionPolicy Bypass -File C:\path\to\rdp-multi.ps1"
Register-ScheduledTask -TaskName RdpMulti -Action $a -Trigger (New-ScheduledTaskTrigger -AtStartup) -User SYSTEM -RunLevel Highest -Force
```

## Usage

```powershell
# report only — shows the DLL version and whether it's patched, changes nothing
powershell -NoProfile -ExecutionPolicy Bypass -File .\rdp-multi.ps1 -Check

# apply the patch (run as Administrator)
powershell -NoProfile -ExecutionPolicy Bypass -File .\rdp-multi.ps1
```

Each concurrent user needs their own Windows account. Signing in twice with the *same* account still takes over the existing session (that is `fSingleSessionPerUser`, which this script leaves alone).

## Rollback

Stop `TermService` and copy the `.bak` back over `termsrv.dll`, or let a Windows cumulative update replace the file.

## Notes

- The byte offset is specific to each `termsrv.dll` build; the script locates the pattern itself rather than hardcoding an address, so it works across builds that share the same instruction sequence.
- Verified on Windows 11 Pro 26H2 (`termsrv.dll` 10.0.26100.10068).
- Modifying `termsrv.dll` to lift the single-session limit is contrary to the Windows client EULA. Use it only on machines you own or are authorised to administer.

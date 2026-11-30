# Concurrent RDP sessions on the EX44's Windows 11 Pro (owner 2026-11-30: "make the ex44 connect to 2+ users via rdp").
# CDefPolicy::Query in termsrv.dll refuses a session when count == max; its jne becomes jmp (found via the public PDB on
# 10.0.26100.10068). Idempotent. Task PabbelRdpMulti reruns it at boot because cumulative updates replace termsrv.dll.
# Rollback: copy the .bak in C:\ProgramData\PabbelLock over termsrv.dll with TermService stopped.
param([switch]$Check)  # -Check: report only
$ErrorActionPreference = 'Stop'
$f = "$env:windir\System32\termsrv.dll"; $dir = 'C:\ProgramData\PabbelLock'; $log = "$dir\rdp-multi.log"
New-Item -ItemType Directory -Force $dir | Out-Null
function Say($m) { $l = (Get-Date -Format s) + " $m"; Add-Content $log $l; $l }
$ver = (Get-Item $f).VersionInfo.FileVersionRaw.ToString()
$b = [IO.File]::ReadAllBytes($f)
$hex = [BitConverter]::ToString($b) -replace '-'
$pat = '448B873C060000448B8F38060000453BC1'  # mov r8d,[rdi+63C]; mov r9d,[rdi+638]; cmp r8d,r9d; then 75 (jne)
function Hits($tail) { $r = @(); $i = $hex.IndexOf($pat + $tail, [StringComparison]::Ordinal); while ($i -ge 0) { if ($i % 2 -eq 0) { $r += $i / 2 }; $i = $hex.IndexOf($pat + $tail, $i + 1, [StringComparison]::Ordinal) }; ,$r }
if ((Hits 'EB').Count -eq 1) { Say "termsrv $ver already patched"; exit 0 }
$at = Hits '75'
if ($at.Count -ne 1) { Say "termsrv $ver : pattern found $($at.Count) times, NOT patched (new build: redo the PDB analysis)"; exit 1 }
if ($Check) { "termsrv $ver unpatched, jne at 0x$('{0:X}' -f ($at[0] + $pat.Length / 2))"; exit 0 }
$bak = "$dir\termsrv-$ver.dll.bak"
if (-not (Test-Path $bak)) { Copy-Item $f $bak }
$b[$at[0] + $pat.Length / 2] = 0xEB
Stop-Service TermService -Force
takeown /f $f /a | Out-Null
icacls $f /grant '*S-1-5-32-544:F' | Out-Null
for ($n = 0; ; $n++) { try { [IO.File]::WriteAllBytes($f, $b); break } catch { if ($n -ge 10) { throw }; Start-Sleep 2 } }
icacls $f /setowner 'NT SERVICE\TrustedInstaller' | Out-Null
icacls $f /grant:r '*S-1-5-32-544:RX' | Out-Null
Start-Service TermService; Start-Service UmRdpService -EA SilentlyContinue
Say "termsrv $ver patched at 0x$('{0:X}' -f ($at[0] + $pat.Length / 2)), backup $bak"

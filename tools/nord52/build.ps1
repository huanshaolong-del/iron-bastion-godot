param([switch]$MotionOnly, [switch]$ReuseBody, [switch]$Review)
$ErrorActionPreference = 'Stop'
$blender = 'D:\Games\blender-5.2.5-windows-x64\blender.exe'
$godot = 'D:\Games\godot4\godot_console.exe'
$env:NORD_STAGE = 'D:\AGY_Workspace\_runtime\iron_bastion_bench\nord52'
$env:PYTHONDONTWRITEBYTECODE = '1'
$project = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
New-Item -ItemType Directory -Force -Path $env:NORD_STAGE | Out-Null
function Invoke-NordStage {
    param([string] $Tool, [string[]] $Options)
    & $Tool @Options
    if ($LASTEXITCODE -ne 0) { throw "Failed with exit code $LASTEXITCODE ($Tool)" }
}
Push-Location -LiteralPath $project
try {
    if (!(Test-Path -LiteralPath $blender)) { throw 'Install portable Blender 5.2 LTS first' }
    if ($MotionOnly) {
        $env:NORD_ALL_ROSTER = '1'
        Invoke-NordStage $blender @('-b','--factory-startup','--python-exit-code','2','-P','tools\nord52\motion.py')
        Invoke-NordStage $blender @('-b','--factory-startup','--python-exit-code','2','-P','tools\nord52\bake_fp_anims.py')
    } else {
        if (!$ReuseBody) {
            Invoke-NordStage $blender @('-b','--factory-startup','--python-exit-code','2','-P','tools\build_nord_benchmark_blender.py')
        }
        Invoke-NordStage $blender @('-b',"$env:NORD_STAGE\body52.blend",'--python-exit-code','2','-P','tools\nord52\atelier.py')
    }
    Invoke-NordStage $godot @('--headless','--path','.','--import','--log-file',"$env:NORD_STAGE\import.log")
    if ($Review) {
        & (Join-Path $PSScriptRoot 'verify.ps1') -Mode Review
    }
} finally { Pop-Location }

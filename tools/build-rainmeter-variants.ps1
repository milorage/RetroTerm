# Writes the Rainmeter color variants (RetroTerm-<Theme>.ini, Weather-<Theme>.ini, News-<Theme>.ini)
# for every theme in shared/palette.json except green (green is the main skin itself).
# Each variant loads the main skin with @IncludeMain and overrides only the colors, so it stays in sync.
#   powershell -ExecutionPolicy Bypass -File build-rainmeter-variants.ps1 [-Skins <path to Skins\RetroTerm>]
param(
  [string]$Root = (Split-Path $PSScriptRoot -Parent),
  [string]$Skins = (Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'Rainmeter\Skins\RetroTerm')
)
$ErrorActionPreference = 'Stop'
$P = Get-Content (Join-Path $Root 'shared\palette.json') -Raw | ConvertFrom-Json
function Rgb($hex) { $h = $hex.TrimStart('#'); '{0},{1},{2}' -f [Convert]::ToInt32($h.Substring(0,2),16), [Convert]::ToInt32($h.Substring(2,2),16), [Convert]::ToInt32($h.Substring(4,2),16) }
$describe = @{ amber = 'Amber phosphor'; white = 'IBM white phosphor'; cyberpunk = 'Cyberpunk' }
$skinFiles = @(
  @{ Dir = '';         Main = 'RetroTerm.ini'; Title = 'RetroTerm' },
  @{ Dir = 'Weather';  Main = 'Weather.ini';   Title = 'RetroTerm Weather' },
  @{ Dir = 'News';     Main = 'News.ini';      Title = 'RetroTerm News' }
)
foreach ($theme in ($P.PSObject.Properties | Where-Object { $_.Name -notlike '$*' -and $_.Name -ne 'green' } | ForEach-Object Name)) {
  $ui = $P.$theme.ui; $Cap = (Get-Culture).TextInfo.ToTitleCase($theme)
  $what = $(if ($describe[$theme]) { $describe[$theme] } else { $Cap })
  foreach ($s in $skinFiles) {
    $dir = if ($s.Dir) { Join-Path $Skins $s.Dir } else { $Skins }
    $name = [IO.Path]::GetFileNameWithoutExtension($s.Main) + "-$Cap.ini"
    $text = @(
      "; $what variant - loads the main skin and overrides only the colors.",
      '; Edit the main .ini for anything else; this file stays in sync automatically.',
      '[Variables]',
      "@IncludeMain=#CURRENTPATH#$($s.Main)",
      "Fg=$(Rgb $ui.fg)",
      "Dim=$(Rgb $ui.dim)",
      "Bg=$(Rgb $ui.bg)",
      "Warn=$(Rgb $ui.warn)",
      '',
      '[Metadata]',
      "Name=$($s.Title) ($Cap)"
    ) -join "`n"
    # Rainmeter reads UTF-16 LE (with BOM) most reliably, matching the existing variants
    [IO.File]::WriteAllText((Join-Path $dir $name), $text, [Text.Encoding]::Unicode)
    "wrote $($s.Dir)\$name"
  }
}

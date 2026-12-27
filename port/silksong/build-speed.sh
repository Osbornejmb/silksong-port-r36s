#!/usr/bin/env bash
set -euo pipefail
if [ "$#" -ne 2 ]; then
    printf 'Usage: %s GAME_MANAGED_DIRECTORY OUTPUT_DIRECTORY\n' "$0" >&2
    exit 2
fi
source_dir=$(cd -- "$(dirname -- "$0")" && pwd)
managed=$(realpath -- "$1")
mkdir -p -- "$2"
output=$(realpath -- "$2")
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
cp -- "$source_dir/SilksongSpeed.cs" "$source_dir/SilksongGraphics.cs" "$work/"
cat > "$work/SilksongSpeed.csproj" <<'EOF'
<Project Sdk="Microsoft.NET.Sdk">
  <PropertyGroup>
    <TargetFramework>netstandard2.0</TargetFramework>
    <LangVersion>9.0</LangVersion>
    <DisableImplicitFrameworkReferences>true</DisableImplicitFrameworkReferences>
    <NoStdLib>true</NoStdLib>
    <DebugType>none</DebugType>
  </PropertyGroup>
  <ItemGroup>
    <Reference Include="$(GameRef)/*.dll"><Private>false</Private></Reference>
  </ItemGroup>
</Project>
EOF
"${DOTNET:-dotnet}" build "$work/SilksongSpeed.csproj" -c Release -p:GameRef="$managed" -o "$work/out"
install -m 644 "$work/out/SilksongSpeed.dll" "$output/SilksongSpeed.dll"

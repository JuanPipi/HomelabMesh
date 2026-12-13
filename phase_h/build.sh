#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
out=$PWD
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cd "$tmp"
fetch() {
    curl --retry 2 -fsSL "$2" -o "$1"
    echo "$3  $1" | sha256sum -c -
}
m=https://maven.fabricmc.net/net/fabricmc
fetch loader.jar "$m/fabric-loader/0.16.14/fabric-loader-0.16.14.jar" 9ed7b7f4197153ad97d71b4b9cd9148989e8f0c600934b035ce45f3ef003efc0
fetch mixin.jar "$m/sponge-mixin/0.15.5+mixin.0.8.7/sponge-mixin-0.15.5+mixin.0.8.7.jar" 01dd2b778ed5283bce6b6b07d9690d86d956b17a7103efafad47073db1599584
fetch api.jar "$m/fabric-api/fabric-api/0.116.1+1.21.1/fabric-api-0.116.1+1.21.1.jar" 7389421e498a2cf1a3fcc821af30ffdc7e3b154ba62475d2d9c8b708420faabe
fetch intermediary.jar "$m/intermediary/1.21.1/intermediary-1.21.1-v2.jar" e8bd6a4c39e235ee2dc73063558610775c72a2572fa0c6b32915b149074012a6
fetch tiny-remapper.jar "$m/tiny-remapper/0.10.4/tiny-remapper-0.10.4-fat.jar" aff82c3e052d031be8cba33f97a5e4d1b0098f6a9e942f4457706f751b4032b2
fetch server.jar https://piston-data.mojang.com/v1/objects/59353fb40c36d304f2035d51e7d6e6baa98dc05c/server.jar e3bc55693e93cda0188f2e60aea28113fc647c5e85a15fa3d1b347349231b4bb
unzip -joq api.jar '*lifecycle*jar' '*api-base*jar'
unzip -joq server.jar 'META-INF/libraries/*/*.jar' -d libs
unzip -p server.jar 'META-INF/versions/*/*.jar' > vanilla.jar
unzip -p intermediary.jar mappings/mappings.tiny > map.tiny
java -jar tiny-remapper.jar vanilla.jar mapped.jar map.tiny official intermediary
cp=$(printf '%s:' fabric*.jar mapped.jar libs/*.jar loader.jar mixin.jar)
java -m jdk.compiler/com.sun.tools.javac.Main -proc:none -source 21 -target 21 -cp "$cp" -d classes "$out/RegionLab.java"
java -m jdk.jartool/sun.tools.jar.Main --create --file "$out/mesh-h-lab.jar" -C classes . -C "$out" fabric.mod.json

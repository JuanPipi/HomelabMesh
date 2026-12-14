@echo off
setlocal
title Homelab G2 - Reparar mods de TLauncher
set "G2FILE=%~f0"
powershell.exe -NoProfile -Command "try { $t=[IO.File]::ReadAllText($env:G2FILE); & ([scriptblock]::Create(($t -split '(?m)^:G2CODE\r?$',2)[1])) } catch { Write-Host $_.Exception.Message -ForegroundColor Red; exit 1 }"
set "rc=%errorlevel%"
if not "%rc%"=="0" echo No se completo la reparacion.
pause
exit /b %rc%
:G2CODE
$ErrorActionPreference='Stop'
function Closed {
 if(Get-Process -Name java,javaw,TLauncher -ErrorAction SilentlyContinue){throw 'Cerra Minecraft y TLauncher por completo y volve a abrir este BAT.'}
}
function Good($file,$hash){
 return ((Test-Path -LiteralPath $file -PathType Leaf) -and (Get-FileHash -LiteralPath $file -Algorithm SHA512).Hash -eq $hash)
}
function Plain($p){
 while($p){
  if((Test-Path -LiteralPath $p) -and ((Get-Item -Force -LiteralPath $p).Attributes -band [IO.FileAttributes]::ReparsePoint)){throw "Enlace en destino: $p"}
  $p=[IO.Path]::GetDirectoryName($p)
 }
}
$ver='Homelab-G2-1.21.1-Fabric-0.20.1'
$roots=@((Join-Path $env:APPDATA '.minecraft'),($env:APPDATA+'.minecraft'),(Join-Path $env:APPDATA 'Homelab-G2-TL'))
$found=@(foreach($base in $roots){
 $dir=Join-Path $base "versions/$ver"
 if(Test-Path -LiteralPath (Join-Path $dir 'resourcepacks') -PathType Container){$dir}
})
if(!$found.Count){throw "No encontre versions/$ver/resourcepacks. Abri esa version en TLauncher una vez y cerra el juego."}
$game=$found[0]
if($found.Count -gt 1){
 for($i=0;$i -lt $found.Count;$i++){Write-Host "[$($i+1)] $($found[$i])"}
 $n=Read-Host 'Numero de la carpeta que viste al abrir los paquetes de recursos'
 if($n -notmatch '^[1-3]$' -or [int]$n -gt $found.Count){throw 'Opcion invalida'}
 $game=$found[([int]$n-1)]
}
$mods=Join-Path $game 'mods'
Write-Host "Destino: $mods"
Closed
Plain $mods
$items=ConvertFrom-Json -InputObject @'
[
 {
  "path": "mods/adventurez-1.5.3.jar",
  "sha512": "d7f4f4470fedbe25ce3e9f7c1bc59e283f7f36d232e35225ee3f289ae8669d2e57780c8ec8b180da9cb293d2e725cf2055e49f4d8cdd03931f62b280ba27304c",
  "url": "https://cdn.modrinth.com/data/defK2XM3/versions/TTVOzI0u/adventurez-1.5.3.jar"
 },
 {
  "path": "mods/archers-fabric-3.1.3+1.21.1.jar",
  "sha512": "f0c117c9b2e1518467288ad9bb8cfbc461af9cffe7cdfbe95f19cc0e20b94fb24139355eb5342408d68a6ad3a3e15bfdd1dc02259b6bece3ead6c0440f3f63ab",
  "url": "https://cdn.modrinth.com/data/QgooUXAJ/versions/PADcptb0/archers-fabric-3.1.3%2B1.21.1.jar"
 },
 {
  "path": "mods/bettercombat-fabric-2.4.0+1.21.1.jar",
  "sha512": "b6cad9d368a4b0647e0b9949106660f33446c3af41d3343b410d82e6288ec50d174f0773c6ac454638ebcb131fbb33ec4372d76a493435a70cb74a3b978bb311",
  "url": "https://cdn.modrinth.com/data/5sy6g3kz/versions/JJQpBecL/bettercombat-fabric-2.4.0%2B1.21.1.jar"
 },
 {
  "path": "mods/better-end-21.0.11.jar",
  "sha512": "d3094b88202fca1ccc055e8429eac42eac1bd696a82ed650a9f1426cd5b28bd08e0af4d41664ed3fad10d8477c6da7c6be9d626a5664cfbc664844355c97c5b1",
  "url": "https://cdn.modrinth.com/data/gc8OEnCC/versions/4qhBEg6J/better-end-21.0.11.jar"
 },
 {
  "path": "mods/better-nether-21.0.11.jar",
  "sha512": "dacac808b300e03b83b2f618b4cab9f1707aa3040767ed4beeb757b502a4baff009b1986d0cd4830eeec7dd86ed14ad8c8780aa01f763a1f3473ef8ac5a17fbf",
  "url": "https://cdn.modrinth.com/data/MpzVLzy5/versions/M1o6hR2m/better-nether-21.0.11.jar"
 },
 {
  "path": "mods/BOMD-1.10.2-1.21.1.jar",
  "sha512": "64e434b0841d594857191eeed066927f3ade0cd71e39e458fffe3208096398123745de57d1e9fce24842496559cb4614e58f34f85201df093647e20dc41dff8f",
  "url": "https://cdn.modrinth.com/data/du3UfiLL/versions/aSCbUUL1/BOMD-1.10.2-1.21.1.jar"
 },
 {
  "path": "mods/deeperdarker-fabric-1.21-1.3.3-plus-b.jar",
  "sha512": "e549ebb6a408ac852267a1175c00a01d722c6290754cac030221e2390ed8805caf24d29ede5f87e868ad741141a43dfc5e6be9e68dc7390b9669213fee032175",
  "url": "https://cdn.modrinth.com/data/fnAffV0n/versions/3MnQb3Tb/deeperdarker-fabric-1.21-1.3.3-plus-b.jar"
 },
 {
  "path": "mods/DistantHorizons-3.4.1-1.21.1-fabric-neoforge.jar",
  "sha512": "42c3f6ccb2b29f32e6c11d148dc5c2dae1e88df5571968807d089187ba765eee01b20d201bb0771054a731011c680820b29865ad38a7a57c77c0a04fcc236935",
  "url": "https://cdn.modrinth.com/data/uCdwusMi/versions/BoqqUsRP/DistantHorizons-3.4.1-1.21.1-fabric-neoforge.jar"
 },
 {
  "path": "mods/fabric-api-0.116.19+1.21.1.jar",
  "sha512": "f63299c1af20f56938b34cfdd800dceb867906cd02c4c9ff05181c5f2bf4b4511febe4e0ff47541ed22684db560974b4de93952c11cc5ea77165a7c614f26b82",
  "url": "https://cdn.modrinth.com/data/P7dR8mSH/versions/xAFIszFy/fabric-api-0.116.19%2B1.21.1.jar"
 },
 {
  "path": "mods/FarmersDelight-1.21.1-3.3.6+refabricated.jar",
  "sha512": "2667773f31494a1f3e8f6adf2308406fd35f5f05572ef23709fd5450489ff85f789a57b036c1650d1b4b292b9b5ca5c93d2d5d8dc0cb686a6c5831ef872b1f5b",
  "url": "https://cdn.modrinth.com/data/7vxePowz/versions/wbVXT4Ua/FarmersDelight-1.21.1-3.3.6%2Brefabricated.jar"
 },
 {
  "path": "mods/ferritecore-7.0.3-fabric.jar",
  "sha512": "3ad31620fac4ff44327dc7dedbe162b2d978f3f246dc16255a6e400ce9592a0d326fe36a626f3c1bf30a11f813093cbb4dcc107af039cff724d0cdf648541fdf",
  "url": "https://cdn.modrinth.com/data/uXXizFIs/versions/sOzRw3CG/ferritecore-7.0.3-fabric.jar"
 },
 {
  "path": "mods/friendsandfoes-fabric-5.0.7+mc1.21.1.jar",
  "sha512": "595970a4730b02ccfffb32cb27697897aef0fe7d979e1cc808f3d3cd86212bffba357356a8fe3b6f1d9d863b29aed03bec398f55d57bc539ce2c431077845108",
  "url": "https://cdn.modrinth.com/data/POQ2i9zu/versions/mXN1vrcI/friendsandfoes-fabric-5.0.7%2Bmc1.21.1.jar"
 },
 {
  "path": "mods/jei-1.21.1-fabric-19.76.1.484.jar",
  "sha512": "8751468c71ff32b9e6f34a9826cefb971ba84981965e76e6cec10fa65aaa22fb2daaded42aa3a8983077917c1e3dd716b180be47ea8b7a4f0b70bc2a2a98edb2",
  "url": "https://cdn.modrinth.com/data/u6dRKJwZ/versions/VCxABAyw/jei-1.21.1-fabric-19.76.1.484.jar"
 },
 {
  "path": "mods/lithium-fabric-0.15.4+mc1.21.1.jar",
  "sha512": "182064b00e6315e2255b857eaab8eb759e6b042ebd4cc8b855ff0d93f875a5a7188fac49f878d7b29d4ef7e6b6341190ad7f6f6f39f4a6d2c62003468b08e4c6",
  "url": "https://cdn.modrinth.com/data/gvQqBUqZ/versions/N08Z8wog/lithium-fabric-0.15.4%2Bmc1.21.1.jar"
 },
 {
  "path": "mods/lootr-fabric-1.21.1-1.11.38.127.jar",
  "sha512": "6a0d50423c76740b3da18853af743d697127cd38a83b98b363305aae0cf74a18fe9b61a68ffe25498232344fe2d1b325fd960396ae49135f59458ea1ec6efab1",
  "url": "https://cdn.modrinth.com/data/EltpO5cN/versions/nar56EsW/lootr-fabric-1.21.1-1.11.38.127.jar"
 },
 {
  "path": "mods/soulslike-weaponry-1.4.8-1.21.1-fabric.jar",
  "sha512": "5a52c2bcc798f858aebc06547a682efa084a51c434021b5a235b62409707baca7c7132050e5eb2de29c3378181034e01ef684574bf76c6e3004b9582b0c75c93",
  "url": "https://cdn.modrinth.com/data/oX6SohLj/versions/pugWsECf/soulslike-weaponry-1.4.8-1.21.1-fabric.jar"
 },
 {
  "path": "mods/modernfix-fabric-5.25.1+mc1.21.1.jar",
  "sha512": "dc67d6e023e1fcdeaf7837917c477cba212c611dfc2463c6ea021319c644087c79b477e0ea8194e113ddd7332fd5c6d82baa47c291eaac7f4a86252507b4e19f",
  "url": "https://cdn.modrinth.com/data/nmDcB62a/versions/NnNX8LBn/modernfix-fabric-5.25.1%2Bmc1.21.1.jar"
 },
 {
  "path": "mods/mythicmetals-0.24.6+1.21.jar",
  "sha512": "a2541b6d59415be34715e6c23aa47c91af102fc1ef433e4b9f0074dad34be205fd3a48f089426648f8e759a1b7ad5e94ff17c9baf1f9e3fd099c3570286f73bc",
  "url": "https://cdn.modrinth.com/data/bAWzYNRd/versions/fKQ4feyG/mythicmetals-0.24.6%2B1.21.jar"
 },
 {
  "path": "mods/paladins-fabric-3.1.3+1.21.1.jar",
  "sha512": "a7940421a7acf674e1179ff0d298708a369579f46435ee1d2cf032bc11f0f60897a62c0d3c3a602b914123df6fb3f494566aab79252ea9dc6ade99837f604b69",
  "url": "https://cdn.modrinth.com/data/FxXkHaLe/versions/oxt4RIOL/paladins-fabric-3.1.3%2B1.21.1.jar"
 },
 {
  "path": "mods/rogues-fabric-3.1.3+1.21.1.jar",
  "sha512": "1eeaed7dd4131f61d4a80526301618dfcadbb85e3cce6e1182a2523a64b9a5f3169be6874e318ca200fdcb7b59a264c9f08bebd480b2f3f650939d0b0bfd33ce",
  "url": "https://cdn.modrinth.com/data/3MKqoGuP/versions/u72fV2Ep/rogues-fabric-3.1.3%2B1.21.1.jar"
 },
 {
  "path": "mods/simplyswords-fabric-1.70.2-1.21.1.jar",
  "sha512": "96159716b66e3f0f4bd38fd4f1796a66daff95d44ccb68ddaf0aaa7178a8ee445866c7355779b84b706a6eab1989b2a453374280c4b1f762759ca8fc8f2ff445",
  "url": "https://cdn.modrinth.com/data/bK3Ubu9p/versions/3uFjo0ii/simplyswords-fabric-1.70.2-1.21.1.jar"
 },
 {
  "path": "mods/spell_engine-fabric-1.10.9+1.21.1.jar",
  "sha512": "f1b48dd3cb2b68fcb528a4d77e68bc9606574ee7257032b74de05597603d6132620914b4c521fdeec5a46a84246933b3f3b92b44d4a711dffd59a27410ea2b00",
  "url": "https://cdn.modrinth.com/data/XvoWJaA2/versions/PITgFMUu/spell_engine-fabric-1.10.9%2B1.21.1.jar"
 },
 {
  "path": "mods/TechReborn-5.11.19.jar",
  "sha512": "7afde34c9769c7ccb053e8666833ead92cee615655fa187f5301eceac8b56f4d8602340afd2983c2f403ff6b1105f5bc639163b134e11eb64e25c331a224c7cd",
  "url": "https://cdn.modrinth.com/data/3eMENr4V/versions/CNwZZ4FD/TechReborn-5.11.19.jar"
 },
 {
  "path": "mods/the_bumblezone-7.20.3+1.21.1-fabric.jar",
  "sha512": "7ab006b9ffd074d5594b099143f585a04921fc02a268e53be771527d72c1d06232decabf47c89aa35cce8c61484a6d80cea7a025a5e715bcaa61a92dc1b08839",
  "url": "https://cdn.modrinth.com/data/eA8SXqWL/versions/Qv8XSQBb/the_bumblezone-7.20.3%2B1.21.1-fabric.jar"
 },
 {
  "path": "mods/toms_storage_fabric-1.21-2.4.2.jar",
  "sha512": "e38b9b2a2568404da98ce468f93ccca8bc1a5a3c4e57d11c7ebfcf42b1ee9883318a9c7cfc728688ff49383d61149852b4220613a7e8c408309de68a45adccde",
  "url": "https://cdn.modrinth.com/data/XZNI4Cpy/versions/nhRuPk5W/toms_storage_fabric-1.21-2.4.2.jar"
 },
 {
  "path": "mods/travelersbackpack-fabric-1.21.1-10.1.40.jar",
  "sha512": "a9df9a44fe6db535ff293b547fee7be7c248d0b1d9cf84da0c405b0fff59eff25dd7b550acf5f0ea0c75cf7fc07fe554fc581efcba18c4bb306db6aa9e68f205",
  "url": "https://cdn.modrinth.com/data/rlloIFEV/versions/q2nboqiM/travelersbackpack-fabric-1.21.1-10.1.40.jar"
 },
 {
  "path": "mods/waystones-fabric-1.21.1-21.1.48.jar",
  "sha512": "461d691cb2569f0b32d340528b177e47438d66bfcaf8b5289b61ddcd429b9b9b0c8dbe40225cbda5321f90ae8719d92bee5c38c794377936540ae5820fb56716",
  "url": "https://cdn.modrinth.com/data/LOpKHB2A/versions/uapItfsF/waystones-fabric-1.21.1-21.1.48.jar"
 },
 {
  "path": "mods/wizards-fabric-3.1.3+1.21.1.jar",
  "sha512": "ce62927683444e85303298177be0e2d50cb8a73805658fa668de13bac858af77d4ed4171ea8f458c1b5e9605f6818e2099a846aaa63dcee7516d12a48f8cc7d1",
  "url": "https://cdn.modrinth.com/data/NkGaQMDA/versions/YXyLQF2i/wizards-fabric-3.1.3%2B1.21.1.jar"
 },
 {
  "path": "mods/RebornCore-5.11.19.jar",
  "sha512": "c2495cff8f8f0cb3d9e1841d116f1b3171db5b92223947c7b30c43ba4fa95617b935ea7fe6c97c9a9e1df9ef122d7c3c89d524d445ce086d92fe70680a0dcacb",
  "url": "https://cdn.modrinth.com/data/3NCrJdj3/versions/QtkC5plA/RebornCore-5.11.19.jar"
 },
 {
  "path": "mods/trinkets-3.10.0.jar",
  "sha512": "3ea846c945a0559696501ff65b373c8ee8fd9b394604e9910b4ed710c3e07cadc674a615a2c3b385951a42253a418201975df951b3100053ed39afadc70221c9",
  "url": "https://cdn.modrinth.com/data/5aaWibi9/versions/JagCscwi/trinkets-3.10.0.jar"
 },
 {
  "path": "mods/SimplyTooltips-fabric-0.1.5.jar",
  "sha512": "7784a2a39f0dd23c7a50761ae924bd64c4aedeed714af938f6beea46ada54966d89fb382b8ba379bb0e8672ec288b1e05bfc4c097f93cf34d6d6d05e8b877234",
  "url": "https://cdn.modrinth.com/data/6avVoBVB/versions/JNwqmYnu/SimplyTooltips-fabric-0.1.5.jar"
 },
 {
  "path": "mods/mezz_config-1.21.1-fabric-0.7.3.jar",
  "sha512": "74e3c8f8de25cbf6e7dfe5985a890b9581c7190278ddee1cc7cb51bf2aecb496bac9246e41aaa3ba4eb826699195e28cbb5cd2d8f4915e7183a83967d5257d08",
  "url": "https://cdn.modrinth.com/data/7tEfOcA7/versions/n8QZC7c9/mezz_config-1.21.1-fabric-0.7.3.jar"
 },
 {
  "path": "mods/geckolib-fabric-1.21.1-4.9.6.jar",
  "sha512": "5ae4a66aee1e1e1d9d1c03ffd6b5adc81f59c5b572a34c0c9e10ae91032afb0b2f01f8b2af5d45fc700c48c7a3752c06d0b7c7f2132703871fe14332816d91d9",
  "url": "https://cdn.modrinth.com/data/8BmcQJ2H/versions/RqHzSFlo/geckolib-fabric-1.21.1-4.9.6.jar"
 },
 {
  "path": "mods/spell_power-fabric-1.6.0+1.21.1.jar",
  "sha512": "ec8578cd965bd9027d81b16944936307c4751e620747e1724f1e9745882196a9641e181d928dd9ae904b89326317581e7286d282ad0614ae3459f2c7e772850c",
  "url": "https://cdn.modrinth.com/data/8ooWzSQP/versions/IyVyrKj8/spell_power-fabric-1.6.0%2B1.21.1.jar"
 },
 {
  "path": "mods/cloth-config-15.0.166-fabric.jar",
  "sha512": "f6f45ffb35a534d86cffd04131109c5011843ce910a17599485a9658e0697528e2735e8f2253fd7fc3ec8f46d7e0404275ff1bac2327644ed7219961aeaf9551",
  "url": "https://cdn.modrinth.com/data/9s6osm5g/versions/cJ3qekXn/cloth-config-15.0.166-fabric.jar"
 },
 {
  "path": "mods/ranged_weapon_api-fabric-3.0.0+1.21.1.jar",
  "sha512": "c48ad6db449d73e761c2cde06bdec7a7e52c571d51f4da1067b3039530f06b61ae37ca6eabd91eafda97c40b393c40622f92012e95edbbac5a871dcb2966258e",
  "url": "https://cdn.modrinth.com/data/AqaIIO6D/versions/D23XVjUe/ranged_weapon_api-fabric-3.0.0%2B1.21.1.jar"
 },
 {
  "path": "mods/bclib-21.0.13.jar",
  "sha512": "93a5b45e4abcb27af6a8e8f662db9fd4115dfbb9e17adbce642f2217f5d09b48474d6b9e12b0673bdc663668e8d0d71b8fa23307c96c06176df55c090623a00c",
  "url": "https://cdn.modrinth.com/data/BgNRHReB/versions/TxWM7AW8/bclib-21.0.13.jar"
 },
 {
  "path": "mods/resourcefullib-fabric-1.21-3.0.12.jar",
  "sha512": "df8a9586eaa0e2f8e1e6a5651ba79ff6c95327b0ab89cdab4708cc6ed51c3da6829d00e8f176e7e7b7b37d4af8c5bd9e3df047f3a8a04fd1af925d80c774185b",
  "url": "https://cdn.modrinth.com/data/G1hIVOrD/versions/Hf91FuVF/resourcefullib-fabric-1.21-3.0.12.jar"
 },
 {
  "path": "mods/fabric-language-kotlin-1.14.4+kotlin.2.5.0.jar",
  "sha512": "abba59557a24f1a8d01d5d34106bea4ab3af5e20a3329ca09ec838247105eacdcadf8c6bbf8c94a7849623df6b28efab17dd6fbe3729a57c83af982db6e9aac7",
  "url": "https://cdn.modrinth.com/data/Ha28R6CL/versions/5gm6MHc3/fabric-language-kotlin-1.14.4%2Bkotlin.2.5.0.jar"
 },
 {
  "path": "mods/cardinal-components-api-6.1.3.jar",
  "sha512": "db52fc8c4f14dda723b69eec5a52a693fcb1db72e97114cb530ac8a306d95c13a4234ea54bc6e632134038cb05ba551b5240b9187562fb775a4c7bacb681eff1",
  "url": "https://cdn.modrinth.com/data/K01OU20C/versions/nLsCe2VD/cardinal-components-api-6.1.3.jar"
 },
 {
  "path": "mods/structure_pool_api-fabric-1.2.1+1.21.1.jar",
  "sha512": "5db479ad64411a36ab8a4be746625cbd67189a9fb56a5853a9715159afe6cd1f8db5216018330f395211b491ae3cba1da80aa1a66f5904aa17bf18518f71fd3e",
  "url": "https://cdn.modrinth.com/data/LrYZi08Q/versions/Y6aBoKEl/structure_pool_api-fabric-1.2.1%2B1.21.1.jar"
 },
 {
  "path": "mods/balm-fabric-1.21.1-21.0.68.jar",
  "sha512": "4be80c0bffabfc1299191b094d9d1455e2edefc040e2d5c107d5d80495bc3f3890304de1ee1fc97d74288e38b1fed24a0c6685ae5b01d46d7fbbedd00dce7e59",
  "url": "https://cdn.modrinth.com/data/MBAkmtvl/versions/miz9Tmdt/balm-fabric-1.21.1-21.0.68.jar"
 },
 {
  "path": "mods/worldweaver-21.0.13.jar",
  "sha512": "d45470e9d1152f6ba0282a4005648738209d8f08bfdc72e147047dc0544ef2ba094689fb6d4d86ee2717dda38cb9fb01bb30743484e48dfb498c9a608ff24fcf",
  "url": "https://cdn.modrinth.com/data/RiN8rDVs/versions/mPmeykPR/worldweaver-21.0.13.jar"
 },
 {
  "path": "mods/YungsApi-1.21.1-Fabric-5.1.9.jar",
  "sha512": "5043333d42236c477f7269d4735ec1e0b782ccabf8152adfd2ed2767ebec9d22c5d05b7cb90464934241fc223b3d12ed4d786ac68b4b0dd46dfe5aa69149b4c3",
  "url": "https://cdn.modrinth.com/data/Ua7DFN59/versions/9rzwORd6/YungsApi-1.21.1-Fabric-5.1.9.jar"
 },
 {
  "path": "mods/lithostitched-1.8.1-fabric-21.1.jar",
  "sha512": "4854c2bccc969c0a84d9600825d899b391353917e26eb5ce8dc190d666c10b59bdbe1c8a63e900c7473d7f774e71e63a2c0e6f9efa7f5577ed90710295bd2cd7",
  "url": "https://cdn.modrinth.com/data/XaDC71GB/versions/GZFp8lnS/lithostitched-1.8.1-fabric-21.1.jar"
 },
 {
  "path": "mods/owo-lib-0.13.0-alpha.15.1+1.21.jar",
  "sha512": "837c2605544cae43677e10230102b085891dcfd455d38c10a2220b959858c9c99ee2b1748dbb330773c39e8be37c617940aecc245b4a7bc3248bcfba2b46840a",
  "url": "https://cdn.modrinth.com/data/ccKDOlHs/versions/7B3jQilk/owo-lib-0.13.0-alpha.15.1%2B1.21.jar"
 },
 {
  "path": "mods/midnightlib-fabric-1.10.0+1.21.1.jar",
  "sha512": "5c1d174ec58bc90e2295a2e97f930bb2a97a5a1f6ee1e956f628237223386c9e40c50655b1238a2368735399472d9a1950d9f1c6ca472d279a57ee04dcf6d11e",
  "url": "https://cdn.modrinth.com/data/codAaoxh/versions/jQ0KXdpD/midnightlib-fabric-1.10.0%2B1.21.1.jar"
 },
 {
  "path": "mods/player-animation-lib-fabric-2.0.4+1.21.1.jar",
  "sha512": "14a931f5cf9f1a767c717a2ae65eb1041d3aab1fbb2c90e3f3a18433ed2f7264674fe40b85c136036fa08d2459543394b65e6866e73e8893e823c5ce37dfd086",
  "url": "https://cdn.modrinth.com/data/gedNE4y2/versions/CkedfDp3/player-animation-lib-fabric-2.0.4%2B1.21.1.jar"
 },
 {
  "path": "mods/fzzy_config-0.7.7+1.21.jar",
  "sha512": "a194badb7c3ab2f3d3ddbf2b2b101ea086b9d3a494f686ad19ed55622acface8de6568d4077021d4fa3314acf2c9d11df0693e64f2a316307b5c6ae883234e50",
  "url": "https://cdn.modrinth.com/data/hYykXjDp/versions/zFccjYag/fzzy_config-0.7.7%2B1.21.jar"
 },
 {
  "path": "mods/alloy-forgery-2.4.1+1.21.jar",
  "sha512": "ded73374818ab224946d60cbbf366374cb5b82d9c6bcd6ae7855dc433863c94ef279d558f7c48dce47c2b2a4046f135afb8c80923b799083b317cb5047b64726",
  "url": "https://cdn.modrinth.com/data/jhl28YkY/versions/czJc7eUX/alloy-forgery-2.4.1%2B1.21.jar"
 },
 {
  "path": "mods/attributefix-fabric-1.21.1-21.1.3.jar",
  "sha512": "0ae9f64b9af206a506722cc11a900f75e8bb137cb9598c0f572ed1c3b993948fc47ebfec54cf0d66043901322c4a0caba220d9e953e0a6b68c244774d65088e5",
  "url": "https://cdn.modrinth.com/data/lOOpEntO/versions/XwbErf6s/attributefix-fabric-1.21.1-21.1.3.jar"
 },
 {
  "path": "mods/runes-fabric-1.3.2+1.21.1.jar",
  "sha512": "44e036f6766463c28ac114e28cf38df1e72b0b2ecbd62db90bd8fa3b493a0ee8272eefef79ad9ffeea69c2d81106d8e77255950ccfb19118d487ca6a49f43e4d",
  "url": "https://cdn.modrinth.com/data/lP9Yrr1E/versions/MUfjgRc2/runes-fabric-1.3.2%2B1.21.1.jar"
 },
 {
  "path": "mods/architectury-13.0.12-fabric.jar",
  "sha512": "e436b24aa54f9401bd0c3bfff95fd8df1fe44ebb7ea6e41aca0b337e09413265fbf96761065b8d7ebf3fabe45bd0fad0dee43d302efbf43e7bb8853dc9c821af",
  "url": "https://cdn.modrinth.com/data/lhGA9TYQ/versions/WklfM1A0/architectury-13.0.12-fabric.jar"
 },
 {
  "path": "mods/armor_model_api-fabric-1.1.0+1.21.1.jar",
  "sha512": "a48eb22e1334a8a09fbf1a8e010c0dcc626e61dd0eeddd81565ba64b63a4a112006890603a5ee2053fab2f3e4b6fa095c455a7789861322e99fb8c1678006d5f",
  "url": "https://cdn.modrinth.com/data/onz2NN2n/versions/eqjiejBH/armor_model_api-fabric-1.1.0%2B1.21.1.jar"
 },
 {
  "path": "mods/prickle-fabric-1.21.1-21.1.11.jar",
  "sha512": "d161b19004c72f87763d7ca12b845482e656535991a779211cad248f2646fe83c985f26bbe910290fa514260c7a6bdb5f1dac59bb4774c93c513409a1c3cab07",
  "url": "https://cdn.modrinth.com/data/aaRl8GiW/versions/Ef7P6Rb7/prickle-fabric-1.21.1-21.1.11.jar"
 },
 {
  "path": "mods/bundle-api-fabric-1.1.0.jar",
  "sha512": "2ce5825b7122e42195ee4b1f984631d7354bb1ce3733ccdaebf332322ddf8c9babff328ca5c7c5da11026c35f1fe4a1414e62b6006e0796128b7f74c2696bad4",
  "url": "https://cdn.modrinth.com/data/n8QN6Z1a/versions/b87XqtPa/bundle-api-fabric-1.1.0.jar"
 },
 {
  "path": "mods/bookshelf-fabric-1.21.1-21.1.81.jar",
  "sha512": "bde761951e48ce293dc99290a1e0139dcd10f96c01a0f1ec348e87c416b76f328490e226b5e0eb4fb61224a6f77718bf1c929868f07834f3bdecce8718074f97",
  "url": "https://cdn.modrinth.com/data/uy4Cnpcm/versions/kpkjWpa5/bookshelf-fabric-1.21.1-21.1.81.jar"
 }
]
'@
if($items.Count -ne 57){throw 'Lista de mods incompleta'}
$tag=[guid]::NewGuid().ToString('N')
$stage=Join-Path $game "preparando-$tag"
$backup=Join-Path $game "respaldo-$tag"
$wc=New-Object Net.WebClient
$wc.Headers['User-Agent']='HomelabAdventures/2.1'
[Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12
try{
 [void][IO.Directory]::CreateDirectory($stage)
 $i=0
 foreach($m in $items){
  $i++
  $name=[IO.Path]::GetFileName($m.path)
  $to=Join-Path $stage $name
  Write-Host "[$i/57] $name"
  foreach($base in @($game,$roots[2],$roots[0],$roots[1])){
   $src=Join-Path $base $m.path
   if(Good $src $m.sha512){[IO.File]::Copy($src,$to);break}
  }
  if(!(Test-Path -LiteralPath $to)){
   for($j=1;$j -le 3;$j++){
    try{$wc.DownloadFile([uri]$m.url,$to);if(Good $to $m.sha512){break}}catch{if($j -eq 3){throw}}
    Start-Sleep 2
   }
  }
  if(!(Good $to $m.sha512)){throw "Fallo la verificacion de $name"}
 }
 Closed
 Plain $mods
 if(Test-Path -LiteralPath $mods){
  [IO.Directory]::Move($mods,$backup)
  Write-Host "Respaldo anterior: $backup"
 }
 try{[IO.Directory]::Move($stage,$mods)}catch{
  if((Test-Path -LiteralPath $backup) -and !(Test-Path -LiteralPath $mods)){[IO.Directory]::Move($backup,$mods)}
  throw
 }
 Write-Host 'OK 57/57 mods verificados e instalados.' -ForegroundColor Green
 Write-Host "Abri TLauncher sin cambiar el directorio. Elegi $ver con Java 21."
}finally{
 $wc.Dispose()
 if(Test-Path -LiteralPath $stage){Remove-Item -LiteralPath $stage -Recurse -Force}
}

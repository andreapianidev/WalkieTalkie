#!/bin/zsh
# archivia-store.sh ios|mac <build> [--carica]: la build per lo Store fatta su questo Mac, senza Xcode Cloud.
# <build> deve superare l'ultima su App Store Connect (Xcode Cloud usa il numero della run). Senza --carica si ferma al pacchetto.
set -eu
cd "${0:A:h}/.."
case "${1:-}" in
  ios) scheme=WalkieTalkie; destination='generic/platform=iOS' ;;
  mac) scheme=macTalky; destination='generic/platform=macOS' ;;
  *) print -u2 "archivia-store.sh ios|mac <build> [--carica]"; exit 64 ;;
esac
number=${2:?manca il numero di build}
# Il numero di una beta finisce con una lettera minuscola (24C5033a): Apple rifiuta quello che produce.
for build in $(sw_vers -buildVersion) $(xcodebuild -version | awk '/Build version/ {print $3}'); do
  [[ $build == *[a-z] ]] && { print -u2 "strumenti beta: $build"; exit 1; }
done
[[ $(xcodebuild -version | awk '/^Xcode/ {print $2}') == 27.1 ]] && { print -u2 "Xcode 27.1 e' gia' stato rifiutato da Apple"; exit 1; }
set -a; source ~/.secrets/appstoreconnect-api.env; set +a
out=build.noindex/store/$1; mkdir -p $out; rm -rf $out/Talky.xcarchive $out/pacchetto $out/export.plist
key=(-allowProvisioningUpdates -authenticationKeyPath ${ASC_PRIVATE_KEY_PATH/#\~/$HOME} -authenticationKeyID $ASC_KEY_ID -authenticationKeyIssuerID $ASC_ISSUER_ID)
coda-simulatore esegui --coda compilazione --progetto Talky --stima 12 -- xcodebuild archive -project WalkieTalkie.xcodeproj -scheme $scheme -destination $destination -configuration Release -jobs 2 \
  -derivedDataPath build.noindex -archivePath $out/Talky.xcarchive $key CURRENT_PROJECT_VERSION=$number > $out/archivio.log 2>&1 \
  || { grep -E "error:|ARCHIVE" $out/archivio.log | tail -20; exit 1; }
app=$(print -l $out/Talky.xcarchive/Products/Applications/*.app)
info=$app/Info.plist; [[ $1 == mac ]] && info=$app/Contents/Info.plist
if grep -rlaE 'sk-[A-Za-z0-9]{20,}' $app; then print -u2 "c'e' una chiave a pagamento nell'app"; exit 1; fi
/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' -c 'Print CFBundleVersion' -c 'Print DTXcodeBuild' $info | tr '\n' ' '; print archiviata
where=export; [[ ${3:-} == --carica ]] && where=upload
plutil -create xml1 $out/export.plist
for pair in "method app-store-connect" "destination $where" "teamID ERAK83QBBM" "signingStyle automatic"; do
  plutil -insert ${pair%% *} -string "${pair#* }" $out/export.plist
done
plutil -insert manageAppVersionAndBuildNumber -bool NO $out/export.plist
xcodebuild -exportArchive -archivePath $out/Talky.xcarchive -exportOptionsPlist $out/export.plist -exportPath $out/pacchetto $key \
  > $out/export.log 2>&1 || { grep -E "error" $out/export.log | tail -20; exit 1; }
tail -2 $out/export.log
# Senza dSYM Crashlytics non legge i crash.
if [[ $where == upload ]]; then
  CI_XCODE_SCHEME=$scheme CI_DERIVED_DATA_PATH=$PWD/build.noindex CI_PRIMARY_REPOSITORY_PATH=$PWD \
    CI_ARCHIVE_PATH=$PWD/$out/Talky.xcarchive CI_BUILD_NUMBER=$number ci_scripts/ci_post_xcodebuild.sh | tail -1
fi

#!/bin/sh
# Senza i dSYM Crashlytics scarta i crash: fino alla 4.3.1 quelli di iPhone non li ha letti nessuno.
# Un caricamento andato male si legge nel log ma non ferma la build per lo Store.

symbols="$CI_DERIVED_DATA_PATH/SourcePackages/checkouts/firebase-ios-sdk/Crashlytics/upload-symbols"
plist="$CI_PRIMARY_REPOSITORY_PATH/WalkieTalkie/GoogleService-Info.plist"

[ "$CI_XCODE_SCHEME" = "WalkieTalkie" ] || exit 0
[ -d "$CI_ARCHIVE_PATH/dSYMs" ] || exit 0

if [ ! -x "$symbols" ]; then
    echo "warning: upload-symbols not found, crashes of build $CI_BUILD_NUMBER will stay unreadable"
    exit 0
fi

"$symbols" -gsp "$plist" -p ios "$CI_ARCHIVE_PATH/dSYMs" || echo "warning: dSYM upload failed for build $CI_BUILD_NUMBER"
exit 0

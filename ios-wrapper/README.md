# SURF.EXE iPhone wrapper

Wraps the browser game in `../prototype` + `../data` as an iPhone app (Capacitor). The game runs offline from files
bundled in the app. Bundle ID `com.pelogical.surfexe`, team `3V8DT3XBH6`, automatic signing.

On the Mac (Xcode and CocoaPods installed):

    cd ios-wrapper
    npm install
    npm run sync      # copies the game into the app and runs pod install
    npm run open      # opens Xcode

In Xcode: pick an iPhone or "Any iOS Device", then Product > Archive > Distribute App > TestFlight.
Signing in to the Apple account in Xcode is done by the owner.

Not yet done: app icon and launch screen are Capacitor placeholders. Never built on a Mac yet.

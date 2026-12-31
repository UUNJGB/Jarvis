# Jarvis for iOS 18+
Not yet compiled or tested on a device.

## Get the IPA without a Mac
1. Create a GitHub repository and upload the contents of this folder, including `.github/workflows/ipa.yml` (if the uploader skips that hidden folder, use Add file > Create new file with that path).
2. Actions > Build IPA > Run workflow. Download the `Jarvis-ipa` artifact and unzip it.
3. If the build fails, send the error log back to Claude.

With a Mac: `brew install xcodegen && xcodegen`, open Jarvis.xcodeproj, pick your team and a unique bundle ID, run.

## Sideload
Open Jarvis.ipa in SideStore, AltStore or Sideloadly and sign with your own Apple ID. Free accounts need a refresh every 7 days. Enable Developer Mode if iOS asks.

## Setup
Create an API key at console.anthropic.com (usage is billed) and paste it in Settings. It is stored in the Keychain. Say "Hey Siri, talk to Jarvis", or tap the orb.

## Privacy
Your commands, and any agenda, contact numbers, weather data or memories used to answer them, are sent to Anthropic. Speech recognition may use Apple's servers.

## Features and limits
Voice and typed chat, reminders, calendar, notifications, contacts, weather, web search, calls and message drafts, Maps, websites, apps and Shortcuts, memory.
- No always-on wake word: use Siri.
- Messages and calls need your tap.
- Smart home, Clock alarms and Apple Notes go through Shortcuts you create; tell Jarvis their names.
- Not included: native HomeKit, AlarmKit, appearance and notification settings, app icon.

# HouseBusiness

This is a Flutter and Firebase app for buying and selling homes. Sellers post listings with photos. Buyers search with filters, save homes, compare up to 3 side by side, message the seller, and book a time to see the house. Each listing also shows similar homes nearby so buyers can tell if the price makes sense.

Made by Kirtan Patel (solo, undergraduate track). Topic is PropertyPulse (House Marketplace).

## Links

* APK: [Releases page](https://github.com/kirtan232/house_business/releases)
* Slides: [HouseBusiness_Final_Demo.pptx](HouseBusiness_Final_Demo.pptx)
* Demo video: [YouTube](https://youtu.be/IfInRX0-AYQ)
* AI usage log: [AI_Usage_Log.md](AI_Usage_Log.md)

## Install the APK

* Tested on the Android Emulator (Android 17 / API 37, x86_64), built with Flutter 3.47.2
* Download `HouseBusiness-v1.0.0.apk` from the Releases page
* On the phone, open the file and allow "Install unknown apps" if it asks
* Open HouseBusiness and sign up with any email, or use Continue with Google. Pick buyer to browse and book, or seller to post homes
* It needs internet. The homes and photos come from Firebase

## What the app does

* Log in, sign up, and reset your password with email (Firebase Auth)
* Continue with Google on the login and sign up screens. Closing the Google picker just takes you back with no error
* Splash screen checks if you are already logged in and skips the login screen if you are
* Friendly error messages for wrong password, used email, weak password, and no internet
* Wrong password and unknown email show the same message, so nobody can check who has an account
* New users pick buyer or seller, add their name, and can add a photo and phone. The role can't be changed later
* Email and phone are saved in `users/{uid}/private/contact` so only the owner can see them
* Only sellers see "My listings" on the Profile tab
* Sellers can make a listing with title, type, price, beds, baths, sq ft, year built, lot size, address, amenities, and a description. They can save it as a draft or publish it
* Sq ft, year built, lot size, and street address are optional. The form checks everything else before saving
* The address is turned into a map spot with the phone's geocoder. If it can't be found, the listing still saves with just the city and ZIP
* Editing only looks up the map spot again if the address changed
* If there is no internet, the listing is kept on the phone and uploads later, and the app says so
* Leaving the form with unsaved changes asks first
* Sellers can add up to 12 photos. The first one is the cover, and tapping a photo lets you make it the cover or remove it
* A listing needs at least one photo to be published. Drafts can have none
* Photos are made smaller on the phone before uploading. Any photo over 5 MB is skipped with a message
* Photos upload when you save, and the screen shows "Uploading photo 2 of 5". If one fails, trying again only uploads the ones that are left
* Removed photos are deleted from Storage only after the listing saves
* My listings has tabs for Published, Drafts, Sold, and Archived, with a count on each
* From the menu on each listing a seller can edit, publish, move to drafts, mark as sold, relist, archive, or restore. Mark as sold and archive ask first
* A draft with no photos opens the form instead of publishing
* Sellers add viewing times by picking a day, a start time, and 30 min, 45 min, or 1 hour
* A new time must be at least 30 minutes away, within 90 days, and can't overlap another time
* Open times can be removed. Booked times can't, so a buyer's viewing doesn't disappear
* Browse shows published homes as photo cards, newest first, with price, beds, baths, sq ft, and address
* Cards show the home type, a "New" badge for the last 7 days, and how many photos there are
* The feed loads 10 homes at a time and gets the next 10 before you reach the bottom
* Pull down to refresh. If loading fails, the homes already shown stay and there is a Try again button
* Photos are saved on the phone after the first load, so scrolling back and opening the app offline is fast
* The listing page has a photo gallery you can swipe, and tapping a photo opens it full screen with pinch to zoom
* It shows price, beds, baths, sq ft, address, type, year built, lot size, price per sq ft, how long it has been listed, the description, and amenities. Missing facts say "Not listed"
* A small Google map shows where the home is. "Open in Google Maps" opens the Maps app at that spot, or searches the address if there is no map pin
* It shows who listed it, but never their email or phone. Buyers use Message or Book a viewing
* The seller sees "Edit listing" on their own homes instead of Message, and can see their own drafts
* Buyers who open a draft, sold, or archived home get "This home isn't for sale anymore"
* The page updates live if the seller changes the price
* Search by city, ZIP, min and max price, beds (1+ to 4+), and home type. Results show cheapest first with a count
* City search doesn't care about capitals, so "atlanta" finds Atlanta
* Firestore filters by city and price, and the app checks ZIP, beds, and type
* Tap the heart on any home (Browse, Search, or the listing page) to save it. Saved homes are in `users/{uid}/saved`
* The Saved tab shows your saved homes, newest first. If a saved home gets sold or taken down it says so and you can remove it
* Tick 2 or 3 saved homes and tap Compare to see them side by side: price, price per sq ft, sq ft, beds, baths, lot, year built, type, and city
* In the compare table the best value in each row is green, like the lowest price or the most sq ft
* Buyers tap Message on a home to chat with the seller. There is one chat per buyer per home (the ID is `{listingId}_{buyerId}`), so tapping it again opens the same chat
* The chat shows your messages on the right and theirs on the left, with the time. The top bar shows who you are talking to and the home, and tapping it opens the listing
* The Messages tab lists all your chats, newest first
* You can block someone from the chat menu. The security rules stop a blocked person from sending, and they see "You can't send messages to this person"
* If a message doesn't send, your text is put back in the box so you don't lose it
* Book a viewing on a listing shows the seller's open times. Tapping one calls the `bookViewing` Cloud Function. If someone else just took that time, the app shows "Someone just booked that time"
* The Viewings tab shows "Requests for your homes" for sellers and "Homes you're going to see" for everyone, upcoming first, then past
* Sellers can confirm or decline a request, and cancel a confirmed one. Buyers can cancel. Cancel asks first
* When a viewing is cancelled or declined, the `onViewingUpdated` function opens that time again for other buyers
* Each listing shows 3 similar homes with a match % and how the price compares. See Similar Homes below
* Settings (the gear on the Profile tab): Light, Dark, or System mode, Large text, and Sounds on or off. They are saved on the phone so they stay after closing the app
* Crashes are sent to Firebase Crashlytics, both Flutter errors and errors nothing caught. In debug builds the Profile tab has a "Test crash" button to check it works

## How to run

* `flutter pub get`
* `flutter run`
* `flutter test`
* Rules tests (needs Node and Java 21): `cd rules_test`, `npm install`, then `npm test`. This starts the Firestore and Storage emulators, runs the tests, and shuts them down
* For the APK: `flutter build apk --release`

## Firebase setup

* Turn on Email/Password and Google in Authentication
* Add your debug SHA-1 to the Android app in Project settings (needed for Google sign in)
* For the map: in Google Cloud console turn on "Maps SDK for Android", make an API key, and add `MAPS_API_KEY=your-key` to `android/local.properties`. That file is not in git, so the key stays private. Without it the map is blank, but "Open in Google Maps" still works
* Deploy the rules: `firebase deploy --only firestore:rules,storage`

## Seed data

The `seed/` script adds 60 sample homes so the app has something to browse.

* 5 cities around Atlanta (Atlanta, Decatur, Marietta, Smyrna, Alpharetta), 12 homes each
* 54 published, 3 drafts, 3 sold, from 4 demo sellers
* Prices come from $ per sq ft for the city, then type, age, and lot size, plus a little random noise. This gives Similar Homes real patterns to find
* A few homes are missing year built, sq ft, or a map spot on purpose, like real listings
* Each home gets 3 photos and a couple of open viewing times in the next two weeks
* The same homes come out every time, and they are saved in `seed/homes.json`
* Photos are real house photos from Wikimedia Commons that are CC0 or public domain, so there is no copyright problem. `seed/photos/CREDITS.md` lists where each one came from
* The cover is the outside of the home (an apartment building for condos), then a living room, then a kitchen, bedroom, or dining room
* Run `node fetch_photos.js` in `seed/` to download them first. If they aren't there, the script draws simple pictures instead
* Running it again replaces the old sample homes, it doesn't add more

To run it on the real project:

* In the Firebase console go to Project settings, Service accounts, Generate new private key. Save it as `seed/service-account.json` (it is in .gitignore, never commit it)
* `cd seed`, `npm install`, and `node fetch_photos.js`
* Pick a password for the demo accounts: `$env:SEED_PASSWORD = "your-password"` in PowerShell
* `npm run seed -- --yes`
* Demo logins are seller1@example.com to seller4@example.com and demobuyer@example.com, with that password
* If one of those emails already has a real account, the script leaves it alone and skips it
* To remove the sample homes: `npm run seed -- --reset --yes`
* To try it on the emulator first: `npm run seed:emulator`

## Similar Homes

Every listing shows the 3 most similar homes for sale and how its price compares, so buyers can tell if the price makes sense. The code is in `lib/core/similar_homes.dart` and it runs on the phone.

* Each pair of homes gets a score from 0 to 100 made of 6 parts:
* Location 30% - distance between the map spots (0 points at 10 km). With no map spot it uses same ZIP or same city
* Price 25% - 0 points when the prices are 50% apart
* Size 15% - sq ft, 0 points when 50% apart
* Rooms 15% - difference in beds plus baths
* Type 10% - same type is full points, house vs townhouse or condo vs apartment is half
* Age 5% - year built, 0 points when 50 years apart
* Missing sq ft or year built counts as half points, so homes with missing info still show up
* The top 3 published homes are shown with their match %, and short reasons like "Same ZIP" or "Similar price"
* Under them it says something like "Priced about 8% below similar homes (per sq ft)"

How I tested it:

* Ground truth: `seed/make_ground_truth.js` marks which sample homes a buyer would really compare (same city, same kind of home, price within 30%, beds within 1). It is separate code from the app's scoring and is saved in `seed/similar_ground_truth.json`
* Precision@3: of the 3 homes shown, how many are in the ground truth. Tested on the 33 sample homes that have at least 3 real matches
* Result: **86% precision@3**
* A simple baseline (same city, closest price) gets 99% on this ground truth. That is because the ground truth rule is almost the same as the baseline, so this test favors it. The app's score also looks at distance, size, rooms, and age, which the ground truth rule doesn't. A fairer test would need a person to pick the similar homes by hand
* Run it with `flutter test test/similar_homes_test.dart`

## Cloud Functions

These are in `functions/index.js` (JavaScript, region us-east1). They use the Admin SDK, so they can write things the app is not allowed to.

* `bookViewing` - the app calls this to book a time. It runs in a transaction, so if two buyers tap the same time at once only one gets it and the other is told to pick another time. It also checks the home is published and that sellers can't book their own home
* `onMessageCreated` - when a chat message is sent, it saves a short preview and the time on the chat so the Messages tab shows the newest chat on top
* `onViewingUpdated` - when a viewing is cancelled or declined, it opens the time slot again so someone else can book it
* Tests: `cd functions`, `npm install`, then `npm test`. This runs 6 tests on the emulators, including two buyers booking the same time at once
* Deploy: `firebase deploy --only functions`

## Security rules

All of these are in `firestore.rules` and `storage.rules`.

* You can only edit your own profile, and your buyer or seller role can't change after signup
* Your email and phone are only visible to you. Buyers and sellers talk through the app chat
* Only sellers can make listings, and only the owner can edit one. Listings get archived, never deleted
* Buyers only see published listings. Drafts are only visible to the seller
* Only the two people in a chat can read it or send messages, and a blocked user can't send
* Messages can't be edited or deleted
* Viewings can only be booked by a Cloud Function, so two people can't grab the same time slot
* A buyer can cancel a viewing. A seller can confirm, decline, or cancel. Nothing else can change
* Photos must be images under 5 MB, and only the owner can upload them
* There are 60 tests for these rules in `rules_test/`. One checks that all 60 sample homes would pass the listing rules. They check that the allowed things work and the blocked things really get blocked, like a buyer making a listing, someone outside a chat reading it, or a buyer booking a slot directly

## Firestore indexes

These are in `firestore.indexes.json`.

* Browse feed: status + newest first
* Search: status + city + type + price, status + city + price, and status + price
* Search by ZIP: status + ZIP + beds
* My listings: seller + last updated
* Chats: my chats + newest message
* Viewings: buyer or seller + newest first

## Files

* `lib/main.dart` - starts Firebase and the app
* `lib/core/router.dart` - all the routes and the 5 bottom tabs
* `lib/core/theme.dart` - colors and the app look
* `lib/core/similar_homes.dart` - the Similar Homes scoring
* `lib/core/settings.dart` - light/dark mode, large text, and sounds
* `lib/models/` - the user, listing, chat, and viewing data
* `lib/data/` - talks to Firebase (auth, users, listings, photos, saved, chats, viewings) and the geocoder
* `lib/features/` - one folder per part of the app (auth, browse, listing, saved, messages, viewings, seller, profile)
* `test/` - app tests, with fake repositories in `test/fakes/`
* `rules_test/` - security rules tests that run in the Firebase emulator
* `seed/` - script that adds the 60 sample homes
* `functions/` - Cloud Functions for booking and chat previews, with their tests
* `AI_Usage_Log.md` - where and how I used AI
* `HouseBusiness_Final_Demo.pptx` - the final slides

## Tests

There are 209 tests and they all pass.

* 143 app tests (`flutter test`) - form checks, the listing model, search filters, Similar Homes scoring and precision@3, and widget tests for every screen using fake repositories
* 60 security rules tests (`rules_test/`) - 54 for Firestore and 6 for Storage, on the emulator. They include the exact list queries each screen runs
* 6 Cloud Functions tests (`functions/`) - booking, two buyers booking at once, chat preview, and freeing a time, on the emulator

## Known limitations

* Only made and tested for Android, not iOS
* No push notifications, so you only see new messages and viewing updates when you open the app
* Search and Similar Homes do part of the work on the phone, which is fine for a few hundred homes but would get slow with thousands
* The Similar Homes test uses a simple rule instead of real people picking similar homes
* The map needs a Google Maps API key. Without it the map is blank, but Open in Google Maps still works
* The sample homes are made up for testing
* No unread message count and no way to delete your account

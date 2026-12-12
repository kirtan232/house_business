# AI Usage Log

I used an AI coding assistant (Claude) as a helper for this project. It wrote a lot of the first drafts of code and tests. I decided what to build, tested everything on the emulator, and changed or rejected things that were wrong or that I didn't want.

## Log

| Date | Tool | What I asked | What I kept/changed | How I verified |
| --- | --- | --- | --- | --- |
| Nov 27 | Claude Code | Profile setup where you pick buyer or seller | Kept. Email and phone go in a private doc only the owner can read | Made a buyer and a seller account and checked the right screens show up |
| Nov 27–29 | Claude Code | Listing form, photo upload with a cover photo, My listings and viewing times | Kept. Added an "unsaved changes" prompt after the first version didn't work | Made and edited listings on the emulator. Tried an upload in airplane mode |
| Nov 29 | Claude Code | A seed script for 60 sample homes | **Changed.** The first version used made-up placeholder pictures. I didn't want AI or drawn images in the listings, so I added real CC0 / public domain photos instead | Checked the photos and their licenses. They're listed in seed/photos/CREDITS.md |
| Dec 8 | Claude Code | Browse feed, listing details with gallery and map, search with filters | Kept. Fixed dropdowns that overflowed and a Clear button that didn't reset them | Searched with different filters on the emulator. Boundary tests for the price range |
| Dec 8 | Claude Code | Saved homes, compare up to 3, buyer and seller chat with block | Kept | Chatted between two accounts on the emulator. Blocked and unblocked. Rules tests |
| Dec 9 | Claude Code | Cloud Functions for booking a viewing (no double booking) and chat previews | Kept. The first deploy failed with a permission error and worked when we tried again a few minutes later | Function tests on the emulator. Booked the same time from two accounts |
| Dec 9 | Claude Code | Viewings tab | Kept. Fixed a crash with the Confirm button inside a row | Booked, confirmed and cancelled viewings on the emulator |
| Dec 9 | Claude Code | Similar Homes scoring and an evaluation against a baseline | **Rejected** changing the scoring just to beat the baseline. Kept the honest result (86% vs 99%) and explained why in the README | Ran the evaluation test myself and looked at the homes it got wrong |
| Dec 9 | Claude Code | Crashlytics | Kept. Skipped push notifications, Remote Config, Analytics and App Check to keep the scope small | Checked the setup builds and runs |
| Dec 9 | Claude Code | Help with the Viewings tab, which kept loading and then said "couldn't load" | **Fixed a bug the AI made.** The rule used `uid in [buyerId, sellerId]`, which Firestore can't check for list queries. All the AI's tests passed because they only read one doc at a time. Changed it to `buyerId == uid \|\| sellerId == uid` and added tests that run the same queries as the app | Found it by using the app myself. The new rules tests failed with the old rule and passed with the new one. Then it worked on the emulator |
| Dec 9 | Claude Code | A settings page with light/dark mode and volume | **Changed.** The app has no audio, so it's a Sounds on/off switch instead of a volume slider. Also added large text | Switched each setting on the emulator and restarted the app to check it saved |


## How I used it

* AI was a helper, not the one making the decisions. I picked the features, cut scope and decided what to keep.
* I tested every feature on the emulator before committing. All the tests pass (209 total).
* The service account key and the Maps key stay on my computer and are not in git. I have keeped them in a txt file on my computer.
* No AI generated images are used in the app. The house photos are real CC0 / public domain photos.

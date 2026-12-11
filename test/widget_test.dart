import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:house_business/core/maps.dart';
import 'package:house_business/core/settings.dart';
import 'package:house_business/core/widgets/listing_image.dart';
import 'package:house_business/core/widgets/listing_map.dart';
import 'package:house_business/data/auth_repository.dart';
import 'package:house_business/data/chat_repository.dart';
import 'package:house_business/data/geocoder.dart';
import 'package:house_business/data/listing_repository.dart';
import 'package:house_business/data/photo_repository.dart';
import 'package:house_business/data/saved_repository.dart';
import 'package:house_business/data/slot_repository.dart';
import 'package:house_business/data/user_repository.dart';
import 'package:house_business/data/viewing_repository.dart';
import 'package:house_business/main.dart';
import 'package:house_business/models/app_user.dart';
import 'package:house_business/models/listing.dart';
import 'package:house_business/models/viewing.dart';
import 'package:house_business/models/viewing_slot.dart';

import 'fakes/fake_auth_repository.dart';
import 'fakes/fake_chat_repository.dart';
import 'fakes/fake_listing_repository.dart';
import 'fakes/fake_photo_repository.dart';
import 'fakes/fake_saved_repository.dart';
import 'fakes/fake_user_repository.dart';
import 'fakes/fake_viewing_repository.dart';

late FakeAuthRepository auth;
late FakeUserRepository users;
late FakeListingRepository listings;
late FakeGeocoder geocoder;
late FakePhotoPicker picker;
late FakePhotoRepository photos;
late FakeSlotRepository slots;
late FakeSavedRepository saved;
late FakeChatRepository chats;
late FakeViewingRepository viewings;
late List<Uri> openedUrls; // links the app tried to open

Listing makeListing(String id, String sellerId,
        {ListingStatus status = ListingStatus.published,
        String? title,
        int price = 300000,
        int beds = 3,
        String city = 'Atlanta',
        List<String> photos = const ['https://p/1.jpg']}) =>
    Listing(
      id: id,
      sellerId: sellerId,
      status: status,
      title: title ?? 'Home $id',
      price: price,
      type: HomeType.house,
      beds: beds,
      baths: 2,
      city: city,
      zip: '30303',
      photos: photos,
    );

// buyer@test.com already has a buyer profile. New accounts have none.
late SharedPreferences prefs;

Future<void> startApp(WidgetTester tester,
    {AuthUser? user, void Function()? seed, Map<String, Object> savedSettings = const {}}) async {
  SharedPreferences.setMockInitialValues(savedSettings);
  prefs = await SharedPreferences.getInstance();
  auth = FakeAuthRepository(startUser: user);
  users = FakeUserRepository()
    ..addProfile('uid-buyer@test.com', 'Bob Buyer', UserRole.buyer)
    ..addProfile('u1', 'Bob Buyer', UserRole.buyer)
    ..addProfile('s1', 'Sam Seller', UserRole.seller)
    ..addProfile('s2', 'Sue Seller', UserRole.seller);
  listings = FakeListingRepository();
  geocoder = FakeGeocoder();
  picker = FakePhotoPicker();
  photos = FakePhotoRepository();
  slots = FakeSlotRepository();
  saved = FakeSavedRepository();
  chats = FakeChatRepository();
  viewings = FakeViewingRepository();
  openedUrls = [];
  listings.viewerId = user?.uid;
  seed?.call();
  await tester.pumpWidget(ProviderScope(
    overrides: [
      sharedPrefsProvider.overrideWithValue(prefs),
      authRepositoryProvider.overrideWithValue(auth),
      userRepositoryProvider.overrideWithValue(users),
      listingRepositoryProvider.overrideWithValue(listings),
      geocoderProvider.overrideWithValue(geocoder),
      photoPickerProvider.overrideWithValue(picker),
      photoRepositoryProvider.overrideWithValue(photos),
      slotRepositoryProvider.overrideWithValue(slots),
      savedRepositoryProvider.overrideWithValue(saved),
      chatRepositoryProvider.overrideWithValue(chats),
      viewingRepositoryProvider.overrideWithValue(viewings),
      openUrlProvider.overrideWithValue((uri) async {
        openedUrls.add(uri);
        return true;
      }),
    ],
    child: const HouseBusinessApp(),
  ));
  await tester.pumpAndSettle();
}

Finder field(String label) => find.widgetWithText(TextFormField, label);

Future<void> tapText(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text));
  await tester.tap(find.text(text));
  await tester.pumpAndSettle();
}

Future<void> logIn(WidgetTester tester) async {
  await tester.enterText(field('Email'), 'buyer@test.com');
  await tester.enterText(field('Password'), 'secret1');
  await tapText(tester, 'Log in');
}

const browseText = 'Homes for sale';
const setupTitle = 'Set up your profile';

void main() {
  // The photo cache needs the phone's file system, which tests don't have.
  setUpAll(() {
    ListingImage.useSimpleImageForTests = true;
    ListingMap.useSimpleMapForTests = true;
  });

  group('login', () {
    testWidgets('signed out user lands on login', (tester) async {
      await startApp(tester);
      expect(find.text('Welcome back'), findsOneWidget);
    });

    testWidgets('already logged in user goes straight to Browse', (tester) async {
      await startApp(tester, user: const AuthUser(uid: 'u1', email: 'buyer@test.com'));
      expect(find.text(browseText), findsOneWidget);
    });

    testWidgets('empty login form shows field errors', (tester) async {
      await startApp(tester);
      await tapText(tester, 'Log in');
      expect(find.text('Enter your email.'), findsOneWidget);
      expect(find.text('Enter your password.'), findsOneWidget);
    });

    testWidgets('wrong password shows a friendly error and stays on login', (tester) async {
      await startApp(tester);
      await tester.enterText(field('Email'), 'buyer@test.com');
      await tester.enterText(field('Password'), 'nope');
      await tapText(tester, 'Log in');
      expect(find.text('Wrong email or password.'), findsOneWidget);
      expect(find.text('Welcome back'), findsOneWidget);
    });

    testWidgets('no internet shows a connection message', (tester) async {
      await startApp(tester);
      auth.offline = true;
      await logIn(tester);
      expect(find.textContaining("Can't reach the server"), findsOneWidget);
    });

    testWidgets('good login opens the app, log out goes back', (tester) async {
      await startApp(tester);
      await logIn(tester);
      expect(find.text(browseText), findsOneWidget);

      await tester.tap(find.byIcon(Icons.person_outline));
      await tester.pumpAndSettle();
      await tapText(tester, 'Log out');
      expect(find.text('Welcome back'), findsOneWidget);
    });

    testWidgets('forgot password sends the email and shows a neutral message', (tester) async {
      await startApp(tester);
      await tapText(tester, 'Forgot password?');
      await tester.enterText(field('Email'), 'someone@test.com');
      await tapText(tester, 'Send reset link');
      expect(auth.resetEmails, ['someone@test.com']);
      expect(find.textContaining('If that email has an account'), findsOneWidget);
    });
  });

  group('sign up', () {
    testWidgets('checks passwords match, then goes to profile setup', (tester) async {
      await startApp(tester);
      await tapText(tester, 'New here? Create an account');

      await tester.enterText(field('Email'), 'new@test.com');
      await tester.enterText(field('Password'), 'abcdef');
      await tester.enterText(field('Confirm password'), 'abcdeg');
      await tapText(tester, 'Create account');
      expect(find.text("Passwords don't match."), findsOneWidget);

      await tester.enterText(field('Confirm password'), 'abcdef');
      await tapText(tester, 'Create account');
      expect(find.text(setupTitle), findsOneWidget);
    });

    testWidgets('used email shows an error', (tester) async {
      await startApp(tester);
      await tapText(tester, 'New here? Create an account');
      await tester.enterText(field('Email'), 'buyer@test.com');
      await tester.enterText(field('Password'), 'abcdef');
      await tester.enterText(field('Confirm password'), 'abcdef');
      await tapText(tester, 'Create account');
      expect(find.textContaining('already exists'), findsOneWidget);
    });
  });

  group('google', () {
    testWidgets('new Google user goes to setup with name filled in', (tester) async {
      await startApp(tester);
      await tapText(tester, 'Continue with Google');
      expect(find.text(setupTitle), findsOneWidget);
      expect(find.text('Gina Google'), findsOneWidget);
    });

    testWidgets('closing the Google picker stays on login with no error', (tester) async {
      await startApp(tester);
      auth.googleResult = 'cancel';
      await tapText(tester, 'Continue with Google');
      expect(find.text('Welcome back'), findsOneWidget);
      expect(find.textContaining('failed'), findsNothing);
    });

    testWidgets('Google error shows a message', (tester) async {
      await startApp(tester);
      auth.googleResult = 'error';
      await tapText(tester, 'Continue with Google');
      expect(find.text('Google sign in failed. Please try again.'), findsOneWidget);
    });
  });

  group('profile setup', () {
    Future<void> openSetup(WidgetTester tester) async {
      await startApp(tester, user: const AuthUser(uid: 'new1', email: 'new@test.com'));
      expect(find.text(setupTitle), findsOneWidget);
    }

    testWidgets('logged in user with no profile cannot skip setup', (tester) async {
      await openSetup(tester);
      expect(find.byType(NavigationBar), findsNothing);
    });

    testWidgets('must pick a role and enter a name', (tester) async {
      await openSetup(tester);
      await tapText(tester, 'Save and continue');
      expect(find.text('Pick buyer or seller.'), findsOneWidget);
      expect(find.text('Enter your name.'), findsOneWidget);
      expect(users.profiles.containsKey('new1'), isFalse);
    });

    testWidgets('bad phone number is rejected', (tester) async {
      await openSetup(tester);
      await tapText(tester, 'Buy a home');
      await tester.enterText(field('Your name'), 'Nia');
      await tester.enterText(field('Phone (optional)'), '12345');
      await tapText(tester, 'Save and continue');
      expect(find.text('Enter a 10 digit phone number.'), findsOneWidget);
    });

    testWidgets('seller saves profile, opens app, and sees My listings', (tester) async {
      await openSetup(tester);
      await tapText(tester, 'Sell a home');
      await tester.enterText(field('Your name'), 'Nia Seller');
      await tester.enterText(field('Phone (optional)'), '404-555-1234');
      await tapText(tester, 'Save and continue');

      expect(find.text(browseText), findsOneWidget);
      expect(users.profiles['new1']!.role, UserRole.seller);
      expect(users.contacts['new1'], {'email': 'new@test.com', 'phone': '404-555-1234'});

      await tester.tap(find.byIcon(Icons.person_outline));
      await tester.pumpAndSettle();
      expect(find.text('Nia Seller'), findsOneWidget);
      expect(find.text('My listings'), findsOneWidget);
    });

    testWidgets('buyer does not see My listings', (tester) async {
      await startApp(tester, user: const AuthUser(uid: 'u1', email: 'buyer@test.com'));
      await tester.tap(find.byIcon(Icons.person_outline));
      await tester.pumpAndSettle();
      expect(find.text('Buyer'), findsOneWidget);
      expect(find.text('My listings'), findsNothing);
    });

    testWidgets('save failure shows a message and stays on setup', (tester) async {
      await openSetup(tester);
      users.failSave = true;
      await tapText(tester, 'Buy a home');
      await tester.enterText(field('Your name'), 'Nia');
      await tapText(tester, 'Save and continue');
      expect(find.textContaining("Can't reach the server"), findsOneWidget);
      expect(find.text(setupTitle), findsOneWidget);
    });
  });

  group('listing form', () {
    const seller = AuthUser(uid: 's1', email: 's1@test.com');

    // A tall screen so the whole form is built and every field can be found.
    void tallScreen(WidgetTester tester) {
      tester.view.physicalSize = const Size(1080, 4000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
    }

    Listing saved(String id, String sellerId) => Listing(
          id: id,
          sellerId: sellerId,
          status: ListingStatus.published,
          title: 'Old title',
          price: 300000,
          type: HomeType.house,
          beds: 3,
          baths: 2,
          address: '1 Oak St',
          city: 'Atlanta',
          zip: '30303',
          location: const ListingLocation(lat: 33.7, lng: -84.4, geohash: 'dn5bnzzzz'),
          photos: const ['https://old/1.jpg', 'https://old/2.jpg'],
        );

    Future<void> addPhotos(WidgetTester tester, List<PickedPhoto> picked) async {
      picker.next = picked;
      await tapText(tester, 'Add photos');
    }

    Future<void> openNewListing(WidgetTester tester) async {
      tallScreen(tester);
      await startApp(tester, user: seller);
      await tester.tap(find.byIcon(Icons.person_outline));
      await tester.pumpAndSettle();
      await tapText(tester, 'My listings');
      await tapText(tester, 'New listing');
      expect(find.text('Price'), findsOneWidget);
    }

    Future<void> openPath(WidgetTester tester, AuthUser user, String path, {void Function()? seed}) async {
      tallScreen(tester);
      await startApp(tester, user: user, seed: seed);
      GoRouter.of(tester.element(find.byType(NavigationBar))).push(path);
      await tester.pumpAndSettle();
    }

    // Fills every required field and adds one photo so it can be published.
    Future<void> fillRequired(WidgetTester tester, {bool photo = true}) async {
      if (photo) await addPhotos(tester, [fakePhoto()]);
      await tester.enterText(field('Title'), 'Sunny 3 bed near the park');
      await tester.enterText(field('Price'), '350,000');
      await tester.enterText(field('Beds'), '3');
      await tester.enterText(field('Baths'), '2.5');
      await tester.enterText(field('Street address (optional)'), '12 Main St');
      await tester.enterText(field('City'), 'Atlanta');
      await tester.enterText(field('ZIP'), '30303');
    }

    testWidgets('empty form shows errors and saves nothing', (tester) async {
      await openNewListing(tester);
      await tapText(tester, 'Publish');
      expect(find.text('Enter a title.'), findsOneWidget);
      expect(find.text('Enter a price.'), findsOneWidget);
      expect(find.text('Enter the ZIP.'), findsOneWidget);
      expect(find.text('Fix the fields in red.'), findsOneWidget);
      expect(listings.listings, isEmpty);
    });

    testWidgets('seller publishes a listing', (tester) async {
      await openNewListing(tester);
      await fillRequired(tester);
      await tester.enterText(field('Sq ft'), '1600');
      await tapText(tester, 'Condo');
      await tapText(tester, 'Garage');
      await tapText(tester, 'Publish');

      final l = listings.listings.values.single;
      expect(l.sellerId, 's1');
      expect(l.status, ListingStatus.published);
      expect(l.price, 350000);
      expect(l.baths, 2.5);
      expect(l.type, HomeType.condo);
      expect(l.sqft, 1600);
      expect(l.yearBuilt, isNull);
      expect(l.amenities, ['Garage']);
      expect(l.location, isNotNull);
      expect(l.photos, ['https://fake.storage/listing_photos/s1/new1/1-10b.jpg']);
      expect(geocoder.lookups, ['12 Main St, Atlanta, 30303']);

      // Back on My listings with a message.
      expect(find.text('Price'), findsNothing);
      expect(find.textContaining('Listing published.'), findsOneWidget);
    });

    testWidgets('address not found on the map still saves the draft', (tester) async {
      await openNewListing(tester);
      geocoder.found = false;
      await fillRequired(tester);
      await tapText(tester, 'Save as draft');

      final l = listings.listings.values.single;
      expect(l.status, ListingStatus.draft);
      expect(l.location, isNull);
      expect(find.textContaining("couldn't find that address"), findsOneWidget);
    });

    testWidgets('offline save says it will upload later', (tester) async {
      await openNewListing(tester);
      listings.offline = true;
      await fillRequired(tester);
      await tapText(tester, 'Publish');
      expect(find.textContaining('No internet right now'), findsOneWidget);
    });

    testWidgets('server error shows a message and keeps the form', (tester) async {
      await openNewListing(tester);
      listings.failSave = true;
      await fillRequired(tester);
      await tapText(tester, 'Publish');
      expect(find.textContaining("Can't reach the server"), findsOneWidget);
      expect(find.text('Price'), findsOneWidget);
    });

    testWidgets('edit fills the form and skips the map lookup when the address is the same', (tester) async {
      await openPath(tester, seller, '/listing-form/l1',
          seed: () => listings.listings['l1'] = saved('l1', 's1'));
      expect(find.text('Edit listing'), findsOneWidget);
      expect(find.text('Old title'), findsOneWidget);
      expect(find.text('Unpublish'), findsOneWidget);

      await tester.enterText(field('Price'), '289000');
      await tapText(tester, 'Save changes');
      expect(listings.listings['l1']!.price, 289000);
      expect(listings.listings['l1']!.status, ListingStatus.published);
      expect(listings.listings['l1']!.location, isNotNull);
      expect(geocoder.lookups, isEmpty);
    });

    testWidgets("a seller can't edit someone else's listing", (tester) async {
      await openPath(tester, seller, '/listing-form/l2',
          seed: () => listings.listings['l2'] = saved('l2', 's2'));
      expect(find.text('You can only edit your own listings.'), findsOneWidget);
      expect(find.text('Save changes'), findsNothing);
    });

    testWidgets("a buyer can't open the form", (tester) async {
      await openPath(tester, const AuthUser(uid: 'u1', email: 'buyer@test.com'), '/listing-form');
      expect(find.text('Only sellers can make listings.'), findsOneWidget);
    });

    testWidgets('publishing needs a photo, a draft does not', (tester) async {
      await openNewListing(tester);
      await fillRequired(tester, photo: false);
      await tapText(tester, 'Publish');
      expect(find.textContaining('Add at least one photo before publishing'), findsOneWidget);
      expect(listings.listings, isEmpty);

      await tapText(tester, 'Save as draft');
      expect(listings.listings.values.single.photos, isEmpty);
    });

    testWidgets('photos upload in order and the chosen cover goes first', (tester) async {
      await openNewListing(tester);
      await fillRequired(tester, photo: false);
      await addPhotos(tester, [fakePhoto(bytes: 11), fakePhoto(bytes: 12), fakePhoto(bytes: 13)]);
      expect(find.text('Photos (3 of 12)'), findsOneWidget);
      expect(picker.lastLimit, 12);

      // Make the third photo the cover.
      await tester.tap(find.byKey(const ValueKey('photo-2')));
      await tester.pumpAndSettle();
      await tapText(tester, 'Make cover photo');
      await tapText(tester, 'Publish');

      // Uploaded in the new order, into this seller's folder for this listing.
      const base = 'https://fake.storage/listing_photos/s1/new1';
      expect(photos.uploadedPaths.first, startsWith('listing_photos/s1/new1/'));
      expect(listings.listings.values.single.photos, ['$base/1-13b.jpg', '$base/2-11b.jpg', '$base/3-12b.jpg']);
    });

    testWidgets('photos over 5 MB are skipped with a message', (tester) async {
      await openNewListing(tester);
      await addPhotos(tester, [fakePhoto(), fakePhoto(bytes: maxPhotoBytes + 1)]);
      expect(find.text('Photos (1 of 12)'), findsOneWidget);
      expect(find.textContaining('over 5 MB'), findsOneWidget);
    });

    testWidgets('a failed upload keeps the form, and trying again only uploads what is left', (tester) async {
      await openNewListing(tester);
      await fillRequired(tester, photo: false);
      await addPhotos(tester, [fakePhoto(), fakePhoto()]);
      photos.failOnUpload = 1; // the second upload fails

      await tapText(tester, 'Publish');
      expect(find.textContaining("Can't upload photos right now"), findsOneWidget);
      expect(listings.listings, isEmpty);
      expect(photos.uploadedPaths, hasLength(1));

      await tapText(tester, 'Publish');
      expect(photos.uploadedPaths, hasLength(2));
      expect(listings.listings.values.single.photos, hasLength(2));
    });

    testWidgets('removing a saved photo deletes the file after saving', (tester) async {
      await openPath(tester, seller, '/listing-form/l1',
          seed: () => listings.listings['l1'] = saved('l1', 's1'));
      expect(find.text('Photos (2 of 12)'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('photo-0')));
      await tester.pumpAndSettle();
      await tapText(tester, 'Remove photo');
      expect(photos.deleted, isEmpty); // not until the save works

      await tapText(tester, 'Save changes');
      expect(listings.listings['l1']!.photos, ['https://old/2.jpg']);
      expect(photos.deleted, ['https://old/1.jpg']);
    });

    testWidgets('leaving with changes asks first', (tester) async {
      await openNewListing(tester);
      await tester.enterText(field('Title'), 'Half done');
      await tester.pump();

      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      await tapText(tester, 'Keep editing');
      expect(find.text('Half done'), findsOneWidget);

      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      await tapText(tester, 'Discard');
      expect(find.text('Price'), findsNothing);
      expect(listings.listings, isEmpty);
    });
  });

  group('my listings', () {
    const seller = AuthUser(uid: 's1', email: 's1@test.com');

    Future<void> openMyListings(WidgetTester tester, {void Function()? seed}) async {
      await startApp(tester, user: seller, seed: seed);
      await tester.tap(find.byIcon(Icons.person_outline));
      await tester.pumpAndSettle();
      await tapText(tester, 'My listings');
    }

    void seedThree() {
      listings.listings
        ..['p1'] = makeListing('p1', 's1', title: 'Published home')
        ..['d1'] = makeListing('d1', 's1', status: ListingStatus.draft, title: 'Draft home', photos: const [])
        ..['x1'] = makeListing('x1', 's1', status: ListingStatus.sold, title: 'Sold home')
        ..['o1'] = makeListing('o1', 's2', title: 'Someone else home');
    }

    Future<void> openMenu(WidgetTester tester) async {
      await tester.tap(find.byTooltip('Listing options'));
      await tester.pumpAndSettle();
    }

    testWidgets('shows only my listings, split into tabs with counts', (tester) async {
      await openMyListings(tester, seed: seedThree);
      expect(find.text('Published (1)'), findsOneWidget);
      expect(find.text('Drafts (1)'), findsOneWidget);
      expect(find.text('Sold (1)'), findsOneWidget);
      expect(find.text('Archived (0)'), findsOneWidget);
      expect(find.text('Published home'), findsOneWidget);
      expect(find.text('\$300,000'), findsOneWidget);
      expect(find.text('Someone else home'), findsNothing);
    });

    testWidgets('no listings shows a starting message', (tester) async {
      await openMyListings(tester);
      expect(find.textContaining("You haven't listed a home yet"), findsOneWidget);
    });

    testWidgets('mark as sold asks first, then moves it to Sold', (tester) async {
      await openMyListings(tester, seed: seedThree);
      await openMenu(tester);
      await tapText(tester, 'Mark as sold');
      expect(find.text('Mark as sold?'), findsOneWidget);

      await tapText(tester, 'Cancel');
      expect(listings.listings['p1']!.status, ListingStatus.published);

      await openMenu(tester);
      await tapText(tester, 'Mark as sold');
      await tapText(tester, 'Mark as sold'); // the button in the dialog
      expect(listings.listings['p1']!.status, ListingStatus.sold);
      expect(find.text('Sold (2)'), findsOneWidget);
      expect(find.text('Marked as sold.'), findsOneWidget);
    });

    testWidgets('a draft with no photos opens the form instead of publishing', (tester) async {
      await openMyListings(tester, seed: seedThree);
      await tapText(tester, 'Drafts (1)');
      expect(find.text('No photos yet'), findsOneWidget);
      await openMenu(tester);
      await tapText(tester, 'Publish');
      expect(listings.listings['d1']!.status, ListingStatus.draft);
      expect(find.text('Edit listing'), findsOneWidget);
    });

    testWidgets('archive, then restore to drafts', (tester) async {
      await openMyListings(tester, seed: () => listings.listings['p1'] = makeListing('p1', 's1'));
      await openMenu(tester);
      await tapText(tester, 'Archive');
      await tapText(tester, 'Archive'); // confirm
      expect(listings.listings['p1']!.status, ListingStatus.archived);

      await tapText(tester, 'Archived (1)');
      await openMenu(tester);
      expect(find.text('Edit'), findsNothing); // archived listings can only be restored
      await tapText(tester, 'Restore to drafts');
      expect(listings.listings['p1']!.status, ListingStatus.draft);
    });
  });

  group('viewing times', () {
    const seller = AuthUser(uid: 's1', email: 's1@test.com');
    final tomorrow = DateUtils.dateOnly(DateTime.now()).add(const Duration(days: 1));
    DateTime at(int hour, [int minute = 0]) => tomorrow.add(Duration(hours: hour, minutes: minute));

    Future<void> openTimes(WidgetTester tester, {void Function()? seed}) async {
      await startApp(tester, user: seller, seed: () {
        listings.listings['p1'] = makeListing('p1', 's1');
        seed?.call();
      });
      GoRouter.of(tester.element(find.byType(NavigationBar))).push('/viewing-times/p1');
      await tester.pumpAndSettle();
    }

    // Tomorrow at 10:00 AM are the picker defaults, so OK, OK picks that.
    Future<void> addTime(WidgetTester tester, String length) async {
      await tapText(tester, 'Add time');
      await tapText(tester, 'OK'); // date
      await tapText(tester, 'OK'); // time
      await tapText(tester, length);
    }

    testWidgets('seller adds a 30 minute time', (tester) async {
      await openTimes(tester);
      expect(find.textContaining('No viewing times yet'), findsOneWidget);

      await addTime(tester, '30 min');
      final slot = slots.slots['p1']!.single;
      expect(slot.start, at(10));
      expect(slot.end, at(10, 30));
      expect(find.text('Open'), findsOneWidget);
    });

    testWidgets('a time that overlaps another one is rejected', (tester) async {
      await openTimes(tester, seed: () {
        slots.slots['p1'] = [ViewingSlot(id: 'a', start: at(10, 15), end: at(10, 45))];
      });
      await addTime(tester, '30 min');
      expect(find.text('That overlaps another viewing time.'), findsOneWidget);
      expect(slots.slots['p1'], hasLength(1));
    });

    testWidgets('open times can be removed, booked ones cannot', (tester) async {
      await openTimes(tester, seed: () {
        slots.slots['p1'] = [
          ViewingSlot(id: 'open', start: at(9), end: at(9, 30)),
          ViewingSlot(id: 'taken', start: at(11), end: at(11, 30), booked: true),
        ];
      });
      expect(find.text('Booked by a buyer'), findsOneWidget);
      expect(find.byTooltip('Remove time'), findsOneWidget);

      await tester.tap(find.byTooltip('Remove time'));
      await tester.pumpAndSettle();
      expect(slots.slots['p1']!.map((s) => s.id), ['taken']);
    });

    testWidgets('the edit form links to viewing times', (tester) async {
      // Tall screen so the button at the bottom of the form gets built.
      tester.view.physicalSize = const Size(1080, 4000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await openTimes(tester);
      GoRouter.of(tester.element(find.byType(Scaffold).last)).push('/listing-form/p1');
      await tester.pumpAndSettle();
      await tapText(tester, 'Manage viewing times');
      expect(find.text('Viewing times'), findsWidgets);
      expect(find.text('Add time'), findsOneWidget);
    });
  });

  group('browse feed', () {
    const buyer = AuthUser(uid: 'u1', email: 'buyer@test.com');

    // A normal phone screen (about 400 x 890), so cards are the size they are on a real phone.
    setUp(() {
      final view = TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
      view.physicalSize = const Size(1080, 2400);
      view.devicePixelRatio = 2.7;
      addTearDown(view.reset);
    });

    // Prices go 100,001, 100,002, ... so each card can be found by its price.
    void seedHomes(int count) {
      for (var i = 1; i <= count; i++) {
        listings.listings['h$i'] = makeListing('h$i', 's1', price: 100000 + i);
      }
    }

    String priceOf(int i) => '\$${100 + (i ~/ 1000)},${(i % 1000).toString().padLeft(3, '0')}';

    testWidgets('shows published homes as cards, not drafts', (tester) async {
      await startApp(tester, user: buyer, seed: () {
        seedHomes(2);
        listings.listings['d1'] = makeListing('d1', 's1', status: ListingStatus.draft, price: 999000);
      });
      expect(find.text(priceOf(1)), findsOneWidget);
      expect(find.text(priceOf(2)), findsOneWidget);
      expect(find.text('3 bd · 2 ba'), findsNWidgets(2));
      expect(find.text('\$999,000'), findsNothing);
    });

    testWidgets('loads 10 at a time as you scroll, then says that is all', (tester) async {
      await startApp(tester, user: buyer, seed: () => seedHomes(25));
      expect(listings.feedCalls, 1);

      await tester.scrollUntilVisible(find.textContaining("That's all 25 homes"), 600,
          scrollable: find.byType(Scrollable).first);
      await tester.pumpAndSettle();
      expect(listings.feedCalls, 3); // 10 + 10 + 5
      expect(find.text(priceOf(25)), findsOneWidget);
    });

    testWidgets('tapping a card opens that listing', (tester) async {
      await startApp(tester, user: buyer, seed: () => seedHomes(1));
      await tapText(tester, priceOf(1));
      expect(find.text('Book a viewing'), findsOneWidget); // the details page
    });

    testWidgets('no homes yet shows a message', (tester) async {
      await startApp(tester, user: buyer);
      expect(find.textContaining('No homes for sale yet'), findsOneWidget);
    });

    testWidgets('a failed first load shows the error and Try again works', (tester) async {
      await startApp(tester, user: buyer, seed: () {
        seedHomes(1);
        listings.failFeedOnCall = 1;
      });
      expect(find.textContaining("Can't reach the server"), findsOneWidget);

      await tapText(tester, 'Try again');
      expect(find.text(priceOf(1)), findsOneWidget);
    });

    testWidgets('if a later page fails, the homes shown stay and Try again carries on', (tester) async {
      await startApp(tester, user: buyer, seed: () {
        seedHomes(15);
        listings.failFeedOnCall = 2; // the second page
      });
      final list = find.byType(Scrollable).first;
      await tester.scrollUntilVisible(find.text('Try again'), 600, scrollable: list);
      await tester.pumpAndSettle();
      expect(find.textContaining("Can't reach the server"), findsOneWidget);
      expect(find.text(priceOf(10)), findsOneWidget); // first page still there

      await tapText(tester, 'Try again');
      await tester.scrollUntilVisible(find.textContaining("That's all 15 homes"), 600, scrollable: list);
      expect(find.text(priceOf(15)), findsOneWidget);
    });

    testWidgets('pull down to refresh shows a new listing', (tester) async {
      await startApp(tester, user: buyer, seed: () => seedHomes(1));
      listings.listings['h2'] = makeListing('h2', 's1', price: 100002);
      expect(find.text(priceOf(2)), findsNothing);

      await tester.fling(find.text(priceOf(1)), const Offset(0, 400), 1000);
      await tester.pumpAndSettle();
      expect(find.text(priceOf(2)), findsOneWidget);
    });
  });

  group('listing details', () {
    const buyer = AuthUser(uid: 'u1', email: 'buyer@test.com');
    const seller = AuthUser(uid: 's1', email: 's1@test.com');

    // A tall phone so the whole page is built and every section can be found.
    setUp(() {
      final view = TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
      view.physicalSize = const Size(1080, 6000);
      view.devicePixelRatio = 2.7;
      addTearDown(view.reset);
    });

    Listing home({ListingStatus status = ListingStatus.published, ListingLocation? location, int photoCount = 3}) =>
        Listing(
          id: 'h1',
          sellerId: 's1',
          status: status,
          title: 'Sunny 3 bed near the park',
          description: 'Big kitchen and a fenced yard.',
          price: 300000,
          type: HomeType.house,
          beds: 3,
          baths: 2,
          sqft: 1600,
          lotSize: 0.25,
          address: '12 Main St',
          city: 'Atlanta',
          zip: '30303',
          location: location,
          amenities: const ['Garage', 'Yard'],
          photos: [for (var i = 1; i <= photoCount; i++) 'https://p/$i.jpg'],
        );

    const spot = ListingLocation(lat: 33.75, lng: -84.39, geohash: 'dn5bp');

    Future<void> openDetails(WidgetTester tester, AuthUser user, Listing listing) async {
      await startApp(tester, user: user, seed: () => listings.listings['h1'] = listing);
      GoRouter.of(tester.element(find.byType(NavigationBar))).push('/listing/h1');
      await tester.pumpAndSettle();
    }

    testWidgets('shows the price, facts, amenities, map, and seller', (tester) async {
      await openDetails(tester, buyer, home(location: spot));
      expect(find.text('\$300,000'), findsOneWidget);
      expect(find.text('3 bd · 2 ba · 1,600 sq ft'), findsOneWidget);
      expect(find.text('12 Main St, Atlanta, 30303'), findsOneWidget);
      expect(find.text('Not listed'), findsOneWidget); // year built is missing
      expect(find.text('\$188/sq ft'), findsOneWidget);
      expect(find.text('0.25 acres'), findsOneWidget);
      expect(find.text('Garage'), findsOneWidget);
      expect(find.text('Big kitchen and a fenced yard.'), findsOneWidget);
      expect(find.text('Map'), findsOneWidget);
      expect(find.text('Listed by Sam Seller'), findsOneWidget);
      expect(find.text('Message'), findsOneWidget);
      expect(find.text('Book a viewing'), findsOneWidget);
    });

    testWidgets('Open in Google Maps uses the map spot', (tester) async {
      await openDetails(tester, buyer, home(location: spot));
      await tapText(tester, 'Open in Google Maps');
      expect(openedUrls.single.host, 'www.google.com');
      expect(openedUrls.single.queryParameters['query'], '33.75,-84.39');
    });

    testWidgets('with no map pin it searches the address instead', (tester) async {
      await openDetails(tester, buyer, home());
      expect(find.text('Map'), findsNothing);
      expect(find.textContaining('No map pin'), findsOneWidget);
      await tapText(tester, 'Open in Google Maps');
      expect(openedUrls.single.queryParameters['query'], '12 Main St, Atlanta, 30303');
    });

    testWidgets('photos swipe, and tapping one opens them full screen', (tester) async {
      await openDetails(tester, buyer, home());
      expect(find.text('1 / 3'), findsOneWidget);

      await tester.drag(find.byType(PageView), const Offset(-500, 0));
      await tester.pumpAndSettle();
      expect(find.text('2 / 3'), findsOneWidget);

      await tester.tap(find.byType(PageView));
      await tester.pumpAndSettle();
      expect(find.text('2 of 3'), findsOneWidget);
    });

    testWidgets("a buyer can't see a draft and gets a clear message", (tester) async {
      await openDetails(tester, buyer, home(status: ListingStatus.draft));
      expect(find.textContaining("isn't for sale anymore"), findsOneWidget);
      expect(find.text('Book a viewing'), findsNothing);
    });

    testWidgets('the seller sees their own draft with Edit instead of Message', (tester) async {
      await openDetails(tester, seller, home(status: ListingStatus.draft));
      expect(find.text('Draft - only you can see this'), findsOneWidget);
      expect(find.text('Listed by you'), findsOneWidget);
      expect(find.text('Edit listing'), findsOneWidget);
      expect(find.text('Message'), findsNothing);
    });

    testWidgets('shows similar homes with a match score, not the home itself', (tester) async {
      await startApp(tester, user: buyer, seed: () {
        listings.listings['h1'] = home(location: spot);
        listings.listings['h2'] = makeListing('h2', 's2', price: 310000);
        listings.listings['h3'] = makeListing('h3', 's2', price: 900000, beds: 6);
      });
      GoRouter.of(tester.element(find.byType(NavigationBar))).push('/listing/h1');
      await tester.pumpAndSettle();

      expect(find.text('Similar homes'), findsOneWidget);
      expect(find.textContaining('% match'), findsNWidgets(2));
      expect(find.text('\$310,000'), findsOneWidget);
      // The closer match comes first.
      final first = tester.getTopLeft(find.text('\$310,000')).dx;
      final second = tester.getTopLeft(find.text('\$900,000')).dx;
      expect(first, lessThan(second));
    });

    testWidgets('the page updates live when the seller changes the price', (tester) async {
      await openDetails(tester, buyer, home());
      await listings.updateListing(listings.listings['h1']!.copyWith(price: 275000));
      await tester.pumpAndSettle();
      expect(find.text('\$275,000'), findsOneWidget);
    });
  });

  group('search', () {
    const buyer = AuthUser(uid: 'u1', email: 'buyer@test.com');

    setUp(() {
      final view = TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
      view.physicalSize = const Size(1080, 6000);
      view.devicePixelRatio = 2.7;
      addTearDown(view.reset);
    });

    Future<void> openSearch(WidgetTester tester) async {
      await startApp(tester, user: buyer, seed: () {
        listings.listings
          ..['a1'] = makeListing('a1', 's1', city: 'Atlanta', beds: 3, price: 310000)
          ..['a2'] = makeListing('a2', 's1', city: 'Atlanta', beds: 2, price: 250000)
          ..['a3'] = makeListing('a3', 's1', city: 'Atlanta', beds: 4, price: 280000)
          ..['d1'] = makeListing('d1', 's1', city: 'Decatur', beds: 4, price: 400000);
      });
      await tester.tap(find.byTooltip('Search and filters'));
      await tester.pumpAndSettle();
    }

    testWidgets('city and beds filters show matches, cheapest first', (tester) async {
      await openSearch(tester);
      await tester.enterText(find.widgetWithText(TextField, 'City'), 'atlanta');
      await tapText(tester, '3+');
      await tester.tap(find.widgetWithText(FilledButton, 'Search'));
      await tester.pumpAndSettle();

      expect(find.text('2 homes, lowest price first'), findsOneWidget);
      final cheap = tester.getTopLeft(find.text('\$280,000')).dy;
      final pricey = tester.getTopLeft(find.text('\$310,000')).dy;
      expect(cheap, lessThan(pricey));
      expect(find.text('\$250,000'), findsNothing); // only 2 beds
      expect(find.text('\$400,000'), findsNothing); // Decatur
    });

    testWidgets('no matches says so', (tester) async {
      await openSearch(tester);
      await tester.enterText(find.widgetWithText(TextField, 'City'), 'Boston');
      await tester.tap(find.widgetWithText(FilledButton, 'Search'));
      await tester.pumpAndSettle();
      expect(find.text('No homes match. Try fewer filters.'), findsOneWidget);
    });

    testWidgets('a short ZIP shows an error and does not search', (tester) async {
      await openSearch(tester);
      await tester.enterText(find.widgetWithText(TextField, 'ZIP'), '303');
      await tester.tap(find.widgetWithText(FilledButton, 'Search'));
      await tester.pumpAndSettle();
      expect(find.text('ZIP must be 5 digits.'), findsOneWidget);
      expect(find.textContaining('lowest price first'), findsNothing);
    });

    testWidgets('a failed search shows a message', (tester) async {
      await openSearch(tester);
      listings.failSearch = true;
      await tester.tap(find.widgetWithText(FilledButton, 'Search'));
      await tester.pumpAndSettle();
      expect(find.textContaining("Search didn't work"), findsOneWidget);
    });
  });

  group('saved and compare', () {
    const buyer = AuthUser(uid: 'u1', email: 'buyer@test.com');

    setUp(() {
      final view = TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
      view.physicalSize = const Size(1080, 6000);
      view.devicePixelRatio = 2.7;
      addTearDown(view.reset);
    });

    Future<void> openSaved(WidgetTester tester, {List<String> savedIds = const []}) async {
      await startApp(tester, user: buyer, seed: () {
        listings.listings
          ..['a'] = makeListing('a', 's1', price: 300000)
          ..['b'] = makeListing('b', 's1', price: 250000)
          ..['c'] = makeListing('c', 's1', price: 400000)
          ..['d'] = makeListing('d', 's1', price: 500000)
          ..['gone'] = makeListing('gone', 's1', status: ListingStatus.sold);
        saved.saved['u1'] = List.of(savedIds);
      });
      await tester.tap(find.text('Saved'));
      await tester.pumpAndSettle();
    }

    testWidgets('the heart on Browse saves a home and it shows on Saved', (tester) async {
      await startApp(tester, user: buyer, seed: () => listings.listings['a'] = makeListing('a', 's1'));
      await tester.tap(find.byTooltip('Save'));
      await tester.pumpAndSettle();
      expect(saved.saved['u1'], ['a']);
      expect(find.byTooltip('Remove from saved'), findsOneWidget);

      await tester.tap(find.text('Saved'));
      await tester.pumpAndSettle();
      expect(find.text('\$300,000'), findsOneWidget);
    });

    testWidgets('no saved homes shows how to save one', (tester) async {
      await openSaved(tester);
      expect(find.textContaining('Tap the heart'), findsOneWidget);
    });

    testWidgets("a sold saved home says so and can be removed", (tester) async {
      await openSaved(tester, savedIds: ['gone', 'a']);
      expect(find.text("This home isn't for sale anymore"), findsOneWidget);
      await tapText(tester, 'Remove');
      expect(saved.saved['u1'], ['a']);
      expect(find.text("This home isn't for sale anymore"), findsNothing);
    });

    testWidgets('pick 2 homes and compare them, lowest price in green', (tester) async {
      await openSaved(tester, savedIds: ['a', 'b', 'c']);
      expect(find.textContaining('Compare ('), findsNothing); // needs 2 picks

      await tester.tap(find.byType(Checkbox).at(0)); // a
      await tester.tap(find.byType(Checkbox).at(1)); // b
      await tester.pumpAndSettle();
      await tapText(tester, 'Compare (2)');

      expect(find.text('Price per sq ft'), findsOneWidget);
      final cheaper = tester.widget<Text>(find.text('\$250,000'));
      final pricier = tester.widget<Text>(find.text('\$300,000'));
      expect(cheaper.style?.color, Colors.green.shade700);
      expect(pricier.style?.color, isNull);
    });

    testWidgets('you can only pick 3 to compare', (tester) async {
      await openSaved(tester, savedIds: ['a', 'b', 'c', 'd']);
      for (var i = 0; i < 4; i++) {
        await tester.tap(find.byType(Checkbox).at(i));
        await tester.pumpAndSettle();
      }
      expect(find.text('You can compare up to 3 homes.'), findsOneWidget);
      expect(find.text('Compare (3)'), findsOneWidget);
    });
  });

  group('messages', () {
    const buyer = AuthUser(uid: 'u1', email: 'buyer@test.com');

    setUp(() {
      final view = TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
      view.physicalSize = const Size(1080, 2400);
      view.devicePixelRatio = 2.7;
      addTearDown(view.reset);
    });

    // The buyer opens the listing and taps Message.
    Future<void> openChat(WidgetTester tester, {void Function()? seed}) async {
      await startApp(tester, user: buyer, seed: () {
        listings.listings['h1'] = makeListing('h1', 's1');
        seed?.call();
      });
      GoRouter.of(tester.element(find.byType(NavigationBar))).push('/listing/h1');
      await tester.pumpAndSettle();
      await tapText(tester, 'Message');
    }

    testWidgets('Message opens one chat with the seller, even if tapped twice', (tester) async {
      await openChat(tester);
      expect(find.text('Sam Seller'), findsOneWidget);
      expect(find.text('Say hi and ask about the home.'), findsOneWidget);

      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      await tapText(tester, 'Message');
      expect(chats.threads.keys, ['h1_u1']);
    });

    testWidgets('sending a message shows it, and an empty one is not sent', (tester) async {
      await openChat(tester);
      await tester.tap(find.byTooltip('Send'));
      await tester.pumpAndSettle();
      expect(chats.messages['h1_u1'], isNull);

      await tester.enterText(find.byType(TextField), 'Is it still for sale?');
      await tester.tap(find.byTooltip('Send'));
      await tester.pumpAndSettle();
      expect(find.text('Is it still for sale?'), findsOneWidget);
      expect(chats.messages['h1_u1']!.single.senderId, 'u1');
    });

    testWidgets('if the seller blocked you, the message is not sent and the text stays', (tester) async {
      await openChat(tester, seed: () => chats.blocked['s1'] = ['u1']);
      await tester.enterText(find.byType(TextField), 'Hello?');
      await tester.tap(find.byTooltip('Send'));
      await tester.pumpAndSettle();
      expect(find.text("You can't send messages to this person."), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Hello?'), findsOneWidget);
    });

    testWidgets('block asks first and then shows a banner', (tester) async {
      await openChat(tester);
      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();
      await tapText(tester, 'Block');
      expect(find.text('Block Sam Seller?'), findsOneWidget);
      await tapText(tester, 'Block');
      expect(chats.blocked['u1'], ['s1']);
      expect(find.text("You blocked Sam Seller. They can't send you messages."), findsOneWidget);
    });

    testWidgets('the Messages tab lists chats with the other person', (tester) async {
      await openChat(tester);
      await tester.tap(find.byType(BackButton)); // chat
      await tester.pumpAndSettle();
      await tester.tap(find.byType(BackButton)); // listing
      await tester.pumpAndSettle();
      await tester.tap(find.text('Messages'));
      await tester.pumpAndSettle();
      expect(find.text('Sam Seller'), findsOneWidget);
      expect(find.text('You asked about Home h1'), findsOneWidget);

      await tapText(tester, 'Sam Seller');
      expect(find.text('Say hi and ask about the home.'), findsOneWidget);
    });
  });

  group('viewings', () {
    const buyer = AuthUser(uid: 'u1', email: 'buyer@test.com');
    const seller = AuthUser(uid: 's1', email: 's1@test.com');
    final tomorrow = DateUtils.dateOnly(DateTime.now()).add(const Duration(days: 1));
    DateTime at(int hour) => tomorrow.add(Duration(hours: hour));

    setUp(() {
      final view = TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
      view.physicalSize = const Size(1080, 2400);
      view.devicePixelRatio = 2.7;
      addTearDown(view.reset);
    });

    Viewing viewing(ViewingStatus status) => Viewing(
          id: 'v1',
          listingId: 'h1',
          listingTitle: 'Home h1',
          buyerId: 'u1',
          sellerId: 's1',
          start: at(10),
          end: at(10).add(const Duration(minutes: 30)),
          status: status,
        );

    Future<void> openBooking(WidgetTester tester, {void Function()? seed}) async {
      await startApp(tester, user: buyer, seed: () {
        listings.listings['h1'] = makeListing('h1', 's1');
        seed?.call();
      });
      GoRouter.of(tester.element(find.byType(NavigationBar))).push('/listing/h1');
      await tester.pumpAndSettle();
      await tapText(tester, 'Book a viewing');
    }

    testWidgets('Book a viewing lists open times only, and booking one says it worked', (tester) async {
      await openBooking(tester, seed: () => slots.slots['h1'] = [
            ViewingSlot(id: 'open', start: at(9), end: at(9).add(const Duration(minutes: 30))),
            ViewingSlot(id: 'taken', start: at(11), end: at(11).add(const Duration(minutes: 30)), booked: true),
          ]);
      final timeRows = find.widgetWithIcon(ListTile, Icons.event_available);
      expect(timeRows, findsOneWidget); // the booked time isn't offered

      await tester.tap(timeRows);
      await tester.pumpAndSettle();
      expect(viewings.booked, [('h1', 'open')]);
      expect(find.textContaining('Viewing requested for'), findsOneWidget);
    });

    testWidgets('no open times tells you to message the seller', (tester) async {
      await openBooking(tester);
      expect(find.textContaining('No open times right now'), findsOneWidget);
    });

    testWidgets("if someone else just got the time, the function's message shows", (tester) async {
      await openBooking(tester, seed: () {
        slots.slots['h1'] = [ViewingSlot(id: 'open', start: at(9), end: at(9).add(const Duration(minutes: 30)))];
        viewings.failBooking = 'Someone just booked that time. Please pick another one.';
      });
      await tester.tap(find.widgetWithIcon(ListTile, Icons.event_available));
      await tester.pumpAndSettle();
      expect(find.text('Someone just booked that time. Please pick another one.'), findsOneWidget);
    });

    testWidgets('the seller confirms a request', (tester) async {
      await startApp(tester, user: seller, seed: () => viewings.viewings.add(viewing(ViewingStatus.requested)));
      await tester.tap(find.text('Viewings'));
      await tester.pumpAndSettle();
      expect(find.text('Requests for your homes'), findsOneWidget);
      expect(find.text('Waiting for seller'), findsOneWidget);

      await tapText(tester, 'Confirm');
      expect(viewings.viewings.single.status, ViewingStatus.confirmed);
      expect(find.text('Confirmed'), findsOneWidget);
    });

    testWidgets('the buyer can cancel, and it asks first', (tester) async {
      await startApp(tester, user: buyer, seed: () => viewings.viewings.add(viewing(ViewingStatus.confirmed)));
      await tester.tap(find.text('Viewings'));
      await tester.pumpAndSettle();
      expect(find.text("Homes you're going to see"), findsOneWidget);
      expect(find.text('Confirm'), findsNothing); // only sellers confirm

      await tapText(tester, 'Cancel');
      await tapText(tester, 'Keep it');
      expect(viewings.viewings.single.status, ViewingStatus.confirmed);

      await tapText(tester, 'Cancel');
      await tapText(tester, 'Cancel viewing');
      expect(viewings.viewings.single.status, ViewingStatus.cancelled);
    });
  });

  group('settings', () {
    const buyer = AuthUser(uid: 'u1', email: 'buyer@test.com');

    ThemeMode appTheme(WidgetTester tester) =>
        tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode!;

    Future<void> openSettings(WidgetTester tester, {Map<String, Object> savedSettings = const {}}) async {
      await startApp(tester, user: buyer, savedSettings: savedSettings);
      await tester.tap(find.byIcon(Icons.person_outline));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
    }

    testWidgets('the gear on Profile opens Settings, and Dark switches the app and is saved', (tester) async {
      await openSettings(tester);
      expect(find.text('Appearance'), findsOneWidget);
      expect(appTheme(tester), ThemeMode.system);

      await tapText(tester, 'Dark');
      expect(appTheme(tester), ThemeMode.dark);
      expect(prefs.getString('theme'), 'dark');
    });

    testWidgets('large text and sounds are saved', (tester) async {
      await openSettings(tester);
      await tapText(tester, 'Large text');
      await tapText(tester, 'Sounds'); // on by default, so this turns it off
      expect(prefs.getBool('largeText'), isTrue);
      expect(prefs.getBool('sounds'), isFalse);
    });

    testWidgets('saved settings are used when the app opens', (tester) async {
      await openSettings(tester, savedSettings: {'theme': 'light', 'largeText': true});
      expect(appTheme(tester), ThemeMode.light);
      final largeText = tester.widget<SwitchListTile>(find.widgetWithText(SwitchListTile, 'Large text'));
      expect(largeText.value, isTrue);
    });
  });
}

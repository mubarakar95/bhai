-- Launch step for the free and premium plans. NOT a migration: run by hand, as soon as the
-- new version can be installed from BOTH stores.
--
-- Versions from before the free plan never tell owners that online saving will end, show the
-- old prices, and cannot keep records on the phone only. This makes them ask for the update
-- at the next start, and nothing else in them can be used until then.
--
-- Current owners' free year ends on 31 January 2027 (migration 20261225100000). The app
-- warns from 1 January, so owners get the full 30 days only if this has run by then.
--
-- Online storage is closed for free owners by migration 20261226000000. Run that after this
-- script: older versions drop changes that the server refuses.

-- 41 is the build number of the new version (the part after "+" in pubspec.yaml).
-- The button in old versions opens Google Play on every phone, hence the line for iPhones.
update public.app_config
   set value = value || jsonb_build_object(
         'min_build_number', 41,
         'latest_build_number', 41,
         'min_version', '1.3.0',
         'latest_version', '1.3.0',
         'play_store_url', 'https://play.google.com/store/apps/details?id=com.bhaiapp.bhaiapp',
         'app_store_url', 'https://apps.apple.com/in/app/bhai-app/id1672741263',
         'message', 'A new version of Bhai App is ready. Please update to continue. Your records will not be lost. On an iPhone, open the App Store and search for Bhai App.'),
       updated_at = now()
 where key = 'app_version_config';

"""Shows what is in Google Play, publishes the waiting draft, or updates the store page text.

    python tool/play_draft.py show
    python tool/play_draft.py publish 41
    python tool/play_draft.py page

Publishing sends the draft with that build number to Google for review, for all owners. It
cannot be taken back. "page" sends the text in tool/play_page/ to Google for review. If a release
is being reviewed, Google stops that review and starts again with both. Needs PLAY_STORE_JSON_KEY; run it from the workflow deploy_playstore.yml.
"""
import json
import os
import sys
from pathlib import Path

from google.auth.transport.requests import AuthorizedSession
from google.oauth2.service_account import Credentials

APP = 'https://androidpublisher.googleapis.com/androidpublisher/v3/applications/com.bhaiapp.bhaiapp/edits'
NOTES = """• Now in Malayalam, Hindi and Tamil
• Two looks: Elderly with big buttons, or compact Youth
• New free plan: records are saved on your phone
• Premium for 1, 2 or 3 years: online saving, use on a computer, and a warning about reported guests
• New "cash to receive" PDF
• Buying a plan again keeps the days you have left
• If you already use Bhai App, online saving stays free until 31 January 2027"""

google = AuthorizedSession(Credentials.from_service_account_info(
    json.loads(os.environ['PLAY_STORE_JSON_KEY']),
    scopes=['https://www.googleapis.com/auth/androidpublisher']))


def call(method, url, **options):
    response = google.request(method, url, timeout=60, **options)
    if not response.ok:
        sys.exit(f'Google Play said {response.status_code}: {response.text}')
    return response.json() if response.text else {}


edit = f"{APP}/{call('POST', APP)['id']}"
language = call('GET', f'{edit}/details')['defaultLanguage']
releases = call('GET', f'{edit}/tracks/production').get('releases', [])
for release in releases:
    print(release['status'], release.get('name'), release.get('versionCodes'))

if sys.argv[1] == 'show':
    listing = call('GET', f'{edit}/listings/{language}')
    print(f"Store page ({language}): {listing.get('shortDescription')}\n{listing.get('fullDescription')}")
    call('DELETE', edit)
elif sys.argv[1] == 'page':
    page = Path(__file__).parent / 'play_page'
    text = {'shortDescription': (page / 'short.txt').read_text(encoding='utf-8').strip(),
            'fullDescription': (page / 'full.txt').read_text(encoding='utf-8').strip()}
    for old in call('GET', f'{edit}/listings').get('listings', []):
        print(f"Old text ({old['language']}): {old.get('shortDescription')}\n{old.get('fullDescription')}\n")
    # PATCH leaves the app's name and video as they are.
    call('PATCH', f'{edit}/listings/{language}', json=text)
    call('POST', f'{edit}:commit')
    print(f'The new store page text ({language}) was sent to Google for review.')
else:
    build = sys.argv[2]
    draft = [r for r in releases if r['status'] == 'draft' and r.get('versionCodes') == [build]]
    if len(draft) != 1:
        sys.exit(f'There is no draft with build {build}. Nothing was changed.')
    draft[0]['status'] = 'completed'
    draft[0].setdefault('releaseNotes', [{'language': language, 'text': NOTES}])
    # Google allows one full release, and the new one takes the place of the old one.
    call('PUT', f'{edit}/tracks/production', json={'track': 'production', 'releases': draft})
    call('POST', f'{edit}:commit')
    print(f'Build {build} was sent to Google for review.')

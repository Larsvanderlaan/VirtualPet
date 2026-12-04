#!/usr/bin/env python3
"""Archive the latest dog state per account into a separate PRIVATE repository."""
import base64
import datetime
import json
import os
import re
import sys
import urllib.error
import urllib.parse
import urllib.request


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None  # Never forward bearer tokens to a redirect target.


class Exporter:
    def __init__(self, relay, admin_token, repository, github_token):
        address = urllib.parse.urlsplit(relay)
        if (address.scheme != 'https' or not address.hostname or address.username or address.password
                or address.path not in ('', '/') or address.query or address.fragment):
            raise ValueError('The relay must be an HTTPS origin.')
        if not re.fullmatch(r'[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+', repository):
            raise ValueError('Set the private repository as owner/name.')
        if not re.fullmatch(r'[a-f0-9]{64}', admin_token) or not github_token:
            raise ValueError('Set the relay operator token and GitHub token.')
        self.relay = relay.rstrip('/')
        self.admin_token = admin_token
        self.repo = 'https://api.github.com/repos/' + repository
        self.github_token = github_token
        self.opener = urllib.request.build_opener(NoRedirect())

    def request(self, url, token, body=None):
        data = None if body is None else json.dumps(body).encode()
        request = urllib.request.Request(url, data=data, method='GET' if body is None else 'PUT', headers={
            'Authorization': 'Bearer ' + token, 'Accept': 'application/json', 'Content-Type': 'application/json',
            'User-Agent': 'VirtualPet-Private-Backups', 'X-GitHub-Api-Version': '2022-11-28'})
        with self.opener.open(request, timeout=60) as response:
            return json.load(response)

    def require_private(self):
        if self.request(self.repo, self.github_token).get('private') is not True:
            raise ValueError('Refusing to export dog states: the destination repository is not private.')

    def put_file(self, path, value):
        self.require_private()
        url = self.repo + '/contents/' + urllib.parse.quote(path, safe='/')
        encoded = base64.b64encode((json.dumps(value, indent=2, sort_keys=True) + '\n').encode()).decode()
        previous = None
        try:
            previous = self.request(url, self.github_token)
        except urllib.error.HTTPError as error:
            if error.code != 404:
                raise
        if previous and previous.get('content', '').replace('\n', '') == encoded:
            return
        body = {'message': 'Archive private dog states', 'content': encoded}
        if previous:
            body['sha'] = previous['sha']
        self.request(url, self.github_token, body)

    def export(self):
        self.require_private()  # Check before requesting any dog state.
        day = datetime.datetime.now(datetime.timezone.utc).date().isoformat()
        profiles, cursor = [], ''
        while True:
            page = self.request(self.relay + '/admin/backups?after=' + cursor, self.admin_token)
            for profile in page['profiles']:
                latest = profile['latest']
                record = {'accountID': profile['accountID'], 'name': profile['name'], 'lastBackupAt': None}
                if not re.fullmatch(r'[a-f0-9]{32}', profile['accountID']):
                    raise ValueError('The relay returned an invalid account ID.')
                if latest:
                    backup = latest['backup']
                    if set(backup) - {'version', 'savedAt', 'pet', 'roster'}:
                        raise ValueError('Refusing a snapshot containing unexpected private account data.')
                    path = 'snapshots/' + day + '/' + profile['accountID'] + '.json'
                    self.put_file(path, latest)
                    record.update(lastBackupAt=latest['savedAt'], dogCount=latest['dogCount'], snapshot=path)
                profiles.append(record)
            next_cursor = page.get('next')
            if not next_cursor:
                break
            if not re.fullmatch(r'[a-f0-9]{32}', next_cursor) or next_cursor <= cursor:
                raise ValueError('The relay returned an invalid page cursor.')
            cursor = next_cursor
        ledger = {'version': 1, 'day': day, 'profiles': profiles}
        self.put_file('ledger/' + day + '.json', ledger)
        self.put_file('ledger/latest.json', ledger)
        return len(profiles)


def main():
    try:
        exporter = Exporter(os.environ.get('VIRTUALPET_RELAY_URL', ''),
                            os.environ.get('VIRTUALPET_BACKUP_ADMIN_TOKEN', ''),
                            os.environ.get('VIRTUALPET_BACKUP_REPOSITORY', ''), os.environ.get('GH_TOKEN', ''))
        print(f'Archived the private dog ledger ({exporter.export()} relay accounts).')
    except (ValueError, urllib.error.URLError, KeyError) as error:
        print('Dog ledger export failed: ' + str(error), file=sys.stderr)
        return 1
    return 0


if __name__ == '__main__':
    raise SystemExit(main())

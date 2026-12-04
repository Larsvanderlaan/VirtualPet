import importlib.util
import unittest
from pathlib import Path

spec = importlib.util.spec_from_file_location('backup_export', Path(__file__).parents[1] / 'scripts/export-relay-backups.py')
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)


class ExportTests(unittest.TestCase):
    def exporter(self):
        return module.Exporter('https://relay.test', 'a' * 64, 'owner/private-dogs', 'github-secret')

    def test_refuses_public_repository_before_reading_relay(self):
        exporter = self.exporter()
        urls = []
        def request(url, token, body=None):
            urls.append(url)
            return {'private': False}
        exporter.request = request
        with self.assertRaises(ValueError):
            exporter.export()
        self.assertEqual(urls, [exporter.repo])

    def test_daily_archive_and_ledger_exclude_tokens(self):
        exporter = self.exporter()
        writes = []
        def request(url, token, body=None):
            if url == exporter.repo:
                return {'private': True}
            self.assertEqual(token, 'a' * 64)
            return {'profiles': [{'accountID': 'b' * 32, 'name': 'Nori', 'latest': {
                'id': 'c' * 32, 'savedAt': 1234, 'dogCount': 1,
                'backup': {'version': 1, 'savedAt': 1234, 'pet': {'name': 'Nori'}}}}], 'next': None}
        exporter.request = request
        exporter.put_file = lambda path, value: writes.append((path, value))
        self.assertEqual(exporter.export(), 1)
        self.assertEqual(len(writes), 3)
        self.assertTrue(writes[0][0].startswith('snapshots/'))
        self.assertEqual(writes[-1][0], 'ledger/latest.json')
        self.assertNotIn('github-secret', str(writes))
        self.assertNotIn('a' * 64, str(writes))

    def test_credential_bearing_backup_is_rejected(self):
        exporter = self.exporter()
        exporter.request = lambda url, token, body=None: {'private': True} if url == exporter.repo else {
            'profiles': [{'accountID': 'b' * 32, 'name': 'Nori', 'latest': {'backup': {'social': {'token': 'secret'}}}}]}
        with self.assertRaises(ValueError):
            exporter.export()

    def test_redirects_and_non_https_origins_are_rejected(self):
        self.assertIsNone(module.NoRedirect().redirect_request(None, None, None, None, None, 'https://other.test'))
        with self.assertRaises(ValueError):
            module.Exporter('http://relay.test', 'a' * 64, 'owner/private-dogs', 'token')


if __name__ == '__main__':
    unittest.main()

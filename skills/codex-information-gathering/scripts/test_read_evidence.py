import hashlib
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest import mock

from read_evidence import read_page


class EvidenceTest(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.path = Path(directory.name) / '测试 file.txt'
        self.path.write_bytes('α\r\n找到\r\n找到\r\n四\r\n五'.encode('utf-8-sig'))

    def test_overlapping_hits(self):
        r = read_page(self.path, find='找到', context=1)
        self.assertEqual(r['matching_lines'], 2)
        self.assertEqual(r['text'], '1: α\n2: 找到\n3: 找到\n4: 四\n')
        self.assertIsNone(r['next'])

    def test_paging_long_line(self):
        self.path.write_text('z' * 10001 + '结束', encoding='utf8')
        cursor, pages = None, []
        while True:
            r = read_page(self.path, lines='1:1', cursor=cursor, limit=4096)
            self.assertLessEqual(len(r['text']), 4096)
            pages.append(r['text'])
            cursor = r['next']
            if not cursor:
                break
        self.assertEqual(''.join(pages), '1: ' + 'z' * 10001 + '结束\n')

    def test_invalidated(self):
        c = read_page(self.path, lines='1:3', limit=2)['next']
        for params in [dict(lines='1:2'), dict(find='四')]:
            with self.assertRaises(ValueError):
                read_page(self.path, cursor=c, **params)
        self.path.write_text('a\nb\nc\n', encoding='utf8')
        with self.assertRaises(ValueError):
            read_page(self.path, lines='1:3', cursor=c)

    def test_json(self):
        self.path.write_text('{"a/b":[{"~":false},null],"unrelated":"omitted"}', encoding='utf8')
        self.assertEqual(read_page(self.path, pointer='/a~1b/0/~0')['text'], 'false')
        self.assertEqual(read_page(self.path, pointer='/a~1b/1')['text'], 'null')
        for selector in ['/missing', '/a~1b/-1', '/a~1b/02', '/a~1b/9', '/~5']:
            with self.assertRaises(ValueError):
                read_page(self.path, pointer=selector)
        self.path.write_text('{"a":0,"a":1}', encoding='utf8')
        with self.assertRaises(ValueError):
            read_page(self.path, pointer='/a')

    def test_invalid_inputs(self):
        for args in [dict(lines='0:1'), dict(lines='5:4'), dict(lines='1:6'), dict(find=''),
                     dict(find='α', limit=0), dict(find='四', context=-1), dict(lines='1:2', context=1)]:
            with self.assertRaises(ValueError):
                read_page(self.path, **args)
        for data in (b'\xff', b'abc\x00'):
            self.path.write_bytes(data)
            with self.assertRaises(ValueError):
                read_page(self.path, find='abc')

    def test_chunk_boundaries_and_context(self):
        # The first block ends in CR or inside a multibyte character.
        for suffix in [b'\r\n', '图\n'.encode(), '🚀\n'.encode()]:
            first = b'c' * (64 * 1024 - 6) + b'FOUND' + suffix
            raw = first + b'before\nFOUND\nlast\r'
            self.path.write_bytes(raw)
            expected = raw.decode().splitlines()
            page = read_page(self.path, find='FOUND', context=1, limit=len(raw) + 50)
            self.assertEqual(page['lines'], 4)
            self.assertEqual(page['matching_lines'], 2)
            self.assertEqual(page['sha256'], hashlib.sha256(raw).hexdigest())
            self.assertEqual(page['text'], ''.join(f'{i}: {v}\n' for i, v in enumerate(expected, 1)))
            self.assertEqual(read_page(self.path, lines='2:3')['text'], '2: before\n3: FOUND\n')

    def test_reject_incomplete_or_changed_source(self):
        for raw in (b'\xef\xbb', b'first\n' + b'\n' * 140000 + b'\0'):
            self.path.write_bytes(raw)
            with self.assertRaises(ValueError):
                read_page(self.path, lines='1:1', limit=1)
        self.path.write_bytes(b'test')
        with mock.patch('read_evidence.snapshot', side_effect=[1, 2]):
            with self.assertRaisesRegex(ValueError, 'source changed'):
                read_page(self.path, find='test')

    def test_no_full_file_reads_for_text(self):
        with mock.patch.object(Path, 'read_bytes', side_effect=AssertionError('whole file')):
            self.assertEqual(read_page(self.path, lines='4:4')['text'], '4: 四\n')
        with self.assertRaises(ValueError):
            read_page(self.path, find='四\n')

    def test_paged_json_unicode(self):
        self.path.write_text('{"values":["文本",null,true,42]}', encoding='utf8')
        result = ''
        cursor = None
        while True:
            page = read_page(self.path, pointer='/values', cursor=cursor, limit=3)
            result += page['text']
            cursor = page['next']
            if cursor is None:
                break
        self.assertEqual(json.loads(result), ['文本', None, True, 42])

    def test_unicode_batches(self):
        import io
        from read_evidence import source_blocks

        text = "a\u2028b\x85c\x1ed\v" * 41000
        digest = hashlib.sha256()
        blocks = list(source_blocks(io.BytesIO(text.encode()), digest))
        self.assertGreater(len(blocks), 1)
        self.assertEqual([row for block in blocks for row in block], text.splitlines())
        self.assertEqual(digest.hexdigest(), hashlib.sha256(text.encode()).hexdigest())

    def test_reject_ambiguous_json_even_outside_pointer(self):
        for value in ('{"x":1,"x":2}', '{"x":1,"y":NaN}', '{"x":1,"y":Infinity}'):
            self.path.write_text(value, encoding='utf8')
            with self.assertRaises(ValueError):
                read_page(self.path, pointer='/x')

    def test_one_based_json_item_and_literal_field(self):
        self.path.write_text('{"parts":[{"value":0},{"a/b~c":"验收","private":"omit"}]}', encoding='utf8')
        args = dict(pointer='/parts', item=2, field='a/b~c')
        selected = read_page(self.path, **args)
        self.assertEqual(json.loads(selected['text']), '验收')
        self.assertEqual(selected['item'], 2)
        self.assertEqual(selected['pointer'], '/parts/1/a~1b~0c')
        self.assertEqual(read_page(self.path, pointer=selected['pointer'])['text'], selected['text'])
        self.assertNotIn('omit', json.dumps(selected))
        for invalid in (dict(item=0), dict(item=3), dict(item=-1), dict(item=True),
                        dict(item=1, field='missing'), dict(field='value')):
            with self.assertRaises(ValueError):
                read_page(self.path, pointer='/parts', **invalid)
        for invalid in (dict(pointer='', item=1), dict(lines='1:1', item=1),
                        dict(find='value', item=1)):
            with self.assertRaises(ValueError):
                read_page(self.path, **invalid)

    def test_one_based_cursor_binding(self):
        self.path.write_text('[{"v":"alpha"},{"v":"bravo"}]', encoding='utf8')
        first = read_page(self.path, pointer='', item=1, field='v', limit=2)
        second = read_page(self.path, pointer='', item=1, field='v', cursor=first['next'])
        self.assertEqual(first['text'] + second['text'], '"alpha"')
        for changed in (dict(pointer='', item=2, field='v'), dict(pointer='', item=1),
                        dict(pointer='/0/v')):
            with self.assertRaisesRegex(ValueError, 'stale'):
                read_page(self.path, cursor=first['next'], **changed)

    def test_cli_select_second_field(self):
        self.path.write_text('{"x":[{"status":"failed"},{"status":"passed"}]}', encoding='utf8')
        cmd = [sys.executable, '-B', str(Path(__file__).with_name('read_evidence.py')), str(self.path),
               '--pointer', '/x', '--item', '2', '--field', 'status']
        proc = subprocess.run(cmd, check=True, capture_output=True)
        row = json.loads(proc.stdout)
        self.assertEqual((row['item'], row['pointer'], json.loads(row['text'])), (2, '/x/1/status', 'passed'))

    def test_cli_no_hit_and_failure(self):
        cmd = [sys.executable, '-B', str(Path(__file__).with_name('read_evidence.py'))]
        good = subprocess.run(cmd + [str(self.path), '--find', 'absent'], capture_output=True, check=True)
        self.assertEqual(json.loads(good.stdout)['matching_lines'], 0)
        bad = subprocess.run(cmd + [str(self.path) + '.missing', '--find', 'a'], capture_output=True)
        self.assertEqual(bad.returncode, 2)
        self.assertFalse(bad.stdout)
        self.assertIn('error', json.loads(bad.stderr))


    def test_repeated_literals_and_overlapping_context(self):
        self.path.write_text("a\nab\nx\nb\nz\nz\nz\n", encoding="utf-8")
        r = read_page(self.path, find=["a", "b", "absent"], context=1)
        self.assertEqual(r["matches_by_literal"], [2, 2, 0])
        self.assertEqual(r["matching_lines"], 3)
        self.assertEqual(r["text"], "1: a\n2: ab\n3: x\n4: b\n5: z\n")
        self.assertEqual(read_page(self.path, find=["a", "a"]), read_page(self.path, find="a"))
        with self.assertRaises(ValueError):
            read_page(self.path, find=["", "b"])

    def test_range_union_and_validation(self):
        self.path.write_bytes(b"a\r\nb\nc\rd\ne\nf\n")
        r = read_page(self.path, lines=["5:6", "2:4", "1:3", "2:4"])
        self.assertEqual(r, read_page(self.path, lines="1:6"))
        self.assertEqual(read_page(self.path, lines=("6:6", "1:1"))["text"], "1: a\n6: f\n")
        for value in ([], [2, "1:1"], ["3:2", "2:4"], ["1:1", "3:8"], ["bad", "1:1"]):
            with self.subTest(spans=value), self.assertRaises(ValueError):
                read_page(self.path, lines=value, limit=1)

    def test_multi_pointer_and_fields_preserve_types(self):
        obj = {"a/b": [{"~n": "字", "cost": 0, "eligible": False, "a/b": None, "other": 99}]}
        self.path.write_text(json.dumps(obj), encoding="utf-8")
        r = read_page(self.path, pointer=["/a~1b/0/~0n", "/a~1b/0/a~1b"])
        self.assertEqual(json.loads(r["text"]), {"/a~1b/0/~0n": "字", "/a~1b/0/a~1b": None})
        self.assertEqual(r["pointer_count"], 2)
        value = read_page(self.path, pointer="/a~1b", item=1, field=["cost", "~n", "a/b", "eligible"])
        self.assertEqual(json.loads(value["text"]), {"cost": 0, "~n": "字", "a/b": None, "eligible": False})
        self.assertEqual((value["field_count"], value["pointer"], value["item"]), (4, "/a~1b/0", 1))
        self.assertEqual(value["field_paths"], [
            "/a~1b/0/cost", "/a~1b/0/~0n", "/a~1b/0/a~1b", "/a~1b/0/eligible"])
        for key, ptr in zip(("cost", "~n", "a/b", "eligible"), value["field_paths"]):
            result = read_page(self.path, pointer=ptr)
            self.assertEqual(json.loads(result["text"]), json.loads(value["text"])[key])
        for kwargs in (dict(pointer=["/a~1b", "/bad"]), dict(pointer=["/a~1b", "/a~1b/0"], item=1),
                       dict(pointer="/a~1b", item=1, field=["cost", "missing"])):
            with self.subTest(args=kwargs), self.assertRaises(ValueError):
                read_page(self.path, **kwargs)

    def test_cursor_binds_all_selectors(self):
        self.path.write_text('{"items":[{"a":10,"b":"不错","c":30}]}', encoding="utf-8")
        for options, changed in (
            (dict(pointer=["/items/0/a", "/items/0/b"]), dict(pointer=["/items/0/c", "/items/0/b"])),
            (dict(pointer="/items", item=1, field=["a","b"]), dict(pointer="/items", item=1, field=["c","b"])),
            (dict(find=["items", "不错"]), dict(find=["items", "b"])),
        ):
            result = read_page(self.path, **options, limit=3)
            with self.assertRaises(ValueError):
                read_page(self.path, **changed, limit=3, cursor=result["next"])
            pieces = [result["text"]]
            while result["next"]:
                result = read_page(self.path, **options, limit=3, cursor=result["next"])
                pieces.append(result["text"])
            self.assertEqual("".join(pieces), read_page(self.path, **options)["text"])
        old = read_page(self.path, find="items", limit=4)["next"]
        self.assertEqual(read_page(self.path, find=["items"], cursor=old), read_page(self.path, find="items", cursor=old))

    def test_cli_repeated_selectors_are_never_silently_discarded(self):
        self.path.write_text('{"one":1,"two":2}', encoding="utf-8")
        cmd = [sys.executable, "-B", str(Path(__file__).with_name("read_evidence.py")), str(self.path)]
        first = subprocess.run(cmd + ["--pointer", "/one", "--pointer", "/two"], capture_output=True, check=True)
        self.assertEqual(json.loads(json.loads(first.stdout)["text"]), {"/one": 1, "/two": 2})
        for flag, value in (("--item", "1"), ("--cursor", "0"), ("--limit", "10"), ("--context", "1")):
            fail = subprocess.run(cmd + ["--find", "one", flag, value, flag, value], capture_output=True)
            self.assertEqual(fail.returncode, 2)
            self.assertFalse(fail.stdout)
            self.assertIn(b"only once", fail.stderr)

    def test_brief_cli_revision_and_expansion(self):
        cmd = [sys.executable, "-B", str(Path(__file__).with_name("read_evidence.py")), str(self.path)]
        flags = ["--find", "找到", "--find", "missing", "--limit", "3"]
        full = json.loads(subprocess.check_output(cmd + flags))
        brief = json.loads(subprocess.check_output(cmd + flags + ["--brief"]))
        self.assertEqual(brief["revision"], hashlib.sha256(self.path.read_bytes()).hexdigest()[:16])
        self.assertEqual(brief["matches_by_literal"], [2, 0])
        self.assertNotIn("file", brief)
        self.assertNotIn("sha256", brief)
        self.assertTrue(brief["next"])
        for key in ("next", "chars", "offset", "text", "matches_by_literal", "matching_lines"):
            self.assertEqual(brief[key], full[key])
        main = json.loads(subprocess.check_output(cmd + flags + ["--cursor", brief["next"]]))
        self.assertEqual(main["offset"], 3)
        self.assertEqual(main["sha256"], full["sha256"])
        self.path.write_text("改过的结果", encoding="utf8")
        bad = subprocess.run(cmd + flags + ["--brief", "--cursor", brief["next"]], capture_output=True)
        self.assertEqual(bad.returncode, 2)
        self.assertFalse(bad.stdout)
        self.assertIn("cursor", json.loads(bad.stderr)["error"])

    def test_brief_preserves_complete_or_partial(self):
        from read_evidence import brief_view

        self.path.write_text('{"r":[{"id":0,"v":null}]}', encoding="utf8")
        args = dict(pointer="/r", item=1, field=["id", "v"])
        page = read_page(self.path, **args, limit=8)
        first = brief_view(page)
        last = brief_view(read_page(self.path, **args, cursor=first["next"]))
        self.assertIsNone(last["next"])
        self.assertEqual(last["chars"], first["chars"])
        self.assertEqual(last["offset"], 8)
        self.assertEqual(json.loads(first["text"] + last["text"]), {"id": 0, "v": None})
        self.assertEqual(first["revision"], last["revision"])
        self.assertEqual(last["pointer"], "/r/0")
        self.assertEqual(first["field_paths"], ["/r/0/id", "/r/0/v"])
        self.assertEqual(last["field_paths"], first["field_paths"])
        self.assertIn("sha256", page)
        exact = brief_view(read_page(self.path, **args))
        self.assertIsNone(exact["next"])
        self.assertNotIn("offset", exact)
        no_hit = brief_view(read_page(self.path, find="unavailable"))
        self.assertEqual(no_hit["matching_lines"], 0)
        self.assertEqual(no_hit["text"], "")
        self.assertIsNone(no_hit["next"])


if __name__ == '__main__':
    unittest.main()

import importlib.util
import pathlib
import sys
import unittest

SCRIPT = pathlib.Path(__file__).with_name("update-deps.py")
SPEC = importlib.util.spec_from_file_location("update_deps", SCRIPT)
if SPEC is None or SPEC.loader is None:
    raise RuntimeError("could not load update-deps.py")
update_deps = importlib.util.module_from_spec(SPEC)
sys.modules[SPEC.name] = update_deps
SPEC.loader.exec_module(update_deps)


class UpdateHelpersTests(unittest.TestCase):
    def test_replace_assignment_updates_one_nix_value(self):
        source = 'version = "0.6.65";\nother = "kept";\n'
        self.assertEqual(
            update_deps.replace_assignment(source, "version", "0.6.66"),
            'version = "0.6.66";\nother = "kept";\n',
        )

    def test_replace_block_assignment_updates_only_selected_architecture(self):
        source = '''sources = {
  "x86_64-linux" = {
    url = "https://old.example/x86.tar.gz";
    hash = "old-x86";
  };
  "aarch64-linux" = {
    url = "https://old.example/arm.tar.gz";
    hash = "old-arm";
  };
};
'''
        updated = update_deps.replace_block_assignment(
            source,
            '"x86_64-linux" = {',
            "hash",
            "new-x86",
        )
        self.assertIn('hash = "new-x86";', updated)
        self.assertIn('hash = "old-arm";', updated)

    def test_hex_sha256_converts_to_sri(self):
        self.assertEqual(
            update_deps.sha256_hex_to_sri("00" * 32),
            "sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=",
        )

    def test_extract_fixed_output_hash_matches_fake_hash(self):
        output = """error: hash mismatch in fixed-output derivation:
         specified: sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=
            got: sha256-BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB=
"""
        self.assertEqual(
            update_deps.extract_fixed_output_hash(output, update_deps.FAKE_HASH),
            "sha256-BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB=",
        )

    def test_extract_fixed_output_hash_finds_fake_among_multiple_mismatches(self):
        output = f"""         specified: sha256-CCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCC=
            got: sha256-DDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDD=
         specified: {update_deps.FAKE_HASH}
            got: sha256-BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB=
"""
        self.assertEqual(
            update_deps.extract_fixed_output_hash(output, update_deps.FAKE_HASH),
            "sha256-BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB=",
        )

    def test_extract_fixed_output_hash_ignores_other_mismatch(self):
        output = """         specified: sha256-CCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCC=
            got: sha256-DDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDD=
"""
        self.assertIsNone(
            update_deps.extract_fixed_output_hash(output, update_deps.FAKE_HASH)
        )


if __name__ == "__main__":
    unittest.main()

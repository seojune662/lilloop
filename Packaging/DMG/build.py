# Builds the LIL LOOP disk image with dmgbuild, without the 'pBBk' bookmark
# record: Finder on macOS 26 ignores the background when that record is there,
# and every Finder still reads the older alias record.
import sys, dmgbuild, dmgbuild.core as core
class NoBookmark:
    @staticmethod
    def for_file(path):
        return None
core.Bookmark = NoBookmark
settings_file, volume, out = sys.argv[1:4]
dmgbuild.build_dmg(out, volume, settings_file=settings_file, defines=dict(a.split('=', 1) for a in sys.argv[4:]))

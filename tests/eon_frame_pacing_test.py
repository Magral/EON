"""Small format/percentile regression for the offline Poco timing helper."""
import importlib.util
import pathlib
import unittest

spec = importlib.util.spec_from_file_location(
    "frame_pacing", pathlib.Path(__file__).resolve().parents[1] / "tools/eon-frame-pacing.py"
)
frame_pacing = importlib.util.module_from_spec(spec)
spec.loader.exec_module(frame_pacing)

LAYER = "SurfaceView[com.magral.eon/com.dynamo.android.DefoldActivity]@0(BLAST)#123"


def record(layer=LAYER, refresh=60, hist="16ms=96 33ms=4", heading="present2present"):
    return (f"\ndisplayRefreshRate = {refresh} fps\nrenderRate = 60 fps\nuid = 1234\n"
            f"layerName = {layer}\ntotalFrames = 102\naverageFPS = 59.940\n"
            f"{heading} histogram is as below:\n{hist}\n"
            "post2present histogram is as below:\n1ms=1000\n")


class EonFramePacing(unittest.TestCase):
    def test_selects_single_game_surface_and_both_schema_spellings(self):
        raw = record(layer=LAYER.replace("com.magral.eon/", "com.magral.eon.debug/"))
        raw += record() + record(refresh=120, hist="16ms=99 50ms=1", heading="presentToPresent")
        report = frame_pacing.summarize(raw.replace("\n", "\r\n"))
        self.assertEqual(report["histogram_count"], 200)
        self.assertEqual(report["present_interval_bucket_ms"], {"p50": 16, "p95": 16, "p99": 33})
        self.assertEqual([x["display_refresh_hz"] for x in report["slices"]], [60, 120])
        self.assertEqual(report["slices"][0]["reported_average_fps"], 59.940)

    def test_two_layers_require_exact_selection(self):
        other = LAYER.replace("#123", "#456")
        raw = record() + record(layer=other, hist="33ms=45 50ms=55")
        with self.assertRaisesRegex(ValueError, "несколько"):
            frame_pacing.summarize(raw)
        self.assertEqual(frame_pacing.summarize(raw, other)["present_interval_bucket_ms"]["p95"], 50)

    def test_rejects_unrelated_or_inadequate_input(self):
        for raw in (record(layer="SurfaceView[com.magral.eon2/.Main]#123"),
                    record(hist="17ms=99"), record(heading="present2presentDelta"),
                    record(hist="16ms=100 16ms=1"), record(hist="17ms=0")):
            with self.subTest(raw=raw), self.assertRaises(ValueError):
                frame_pacing.summarize(raw)


if __name__ == "__main__":
    unittest.main()

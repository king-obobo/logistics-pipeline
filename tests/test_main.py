import subprocess
import unittest
from pathlib import Path
from unittest.mock import Mock, call, patch

import main


class PipelineOrchestratorTests(unittest.TestCase):
    def test_runs_download_database_setup_migrations_and_ingestion_in_order(self):
        events = Mock()
        download = Mock()
        compose = Mock()
        ingest = Mock()
        events.attach_mock(download, "download")
        events.attach_mock(compose, "compose")
        events.attach_mock(ingest, "ingest")
        data_dir = Path("test-data")

        with (
            patch("main.download_df", download),
            patch("main.subprocess.run", compose),
            patch("main.ingest", ingest),
        ):
            main.run_pipeline(data_dir=data_dir, dataset="owner/dataset")

        self.assertEqual(
            events.mock_calls,
            [
                call.download(dataset="owner/dataset", output_dir=str(data_dir)),
                call.compose(
                    ["docker", "compose", "up", "-d", "postgres"],
                    cwd=main.PROJECT_ROOT,
                    check=True,
                ),
                call.compose(
                    ["docker", "compose", "run", "--rm", "migrate"],
                    cwd=main.PROJECT_ROOT,
                    check=True,
                ),
                call.ingest(data_dir),
            ],
        )

    def test_stops_before_ingestion_when_docker_compose_fails(self):
        compose_error = subprocess.CalledProcessError(
            returncode=1,
            cmd=["docker", "compose", "up", "-d", "postgres"],
        )
        with (
            patch("main.download_df"),
            patch("main.subprocess.run", side_effect=compose_error),
            patch("main.ingest") as ingest,
        ):
            with self.assertRaises(subprocess.CalledProcessError):
                main.run_pipeline()

        ingest.assert_not_called()


if __name__ == "__main__":
    unittest.main()

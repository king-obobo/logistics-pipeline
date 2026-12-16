import logging
import os
from pathlib import Path
import re
import sys


ROOT_LOGGER_NAME = "logistics"
_FORMAT = "%(asctime)s | %(levelname)-8s | %(name)s | %(message)s"
_DATEFMT = "%Y-%m-%d %H:%M:%S"

class SecretRedactingFilter(logging.Filter):
    """Mask bearer tokens, GitHub PATs, and database credentials in log messages."""

    _PATTERNS: tuple[tuple[re.Pattern[str], str], ...] = (
        (
            re.compile(r"(Bearer\s+)[A-Za-z0-9_\-\.]+", re.IGNORECASE),
            r"\1***REDACTED***",
        ),
        (
            re.compile(r"\b(gh[pousr]_[A-Za-z0-9_]+|github_pat_[A-Za-z0-9_]+)\b"),
            "***REDACTED_GITHUB_TOKEN***",
        ),
        (
            re.compile(r"(postgresql(?:\+\w+)?://[^:\s]+:)([^@\s]+)(@)"),
            r"\1***REDACTED***\3",
        ),
        (re.compile(r"(postgres(?:ql)?(?:\+\w+)?://[^:\s/]+:)([^@\s]+)(@)"), r"\1***REDACTED***\3"),
        (re.compile(r"(?i)(password\s*=\s*)\S+"), r"\1***REDACTED***"),
    )

    @classmethod
    def sanitize(cls, text: str) -> str:
        sanitized = text
        for pattern, replacement in cls._PATTERNS:
            sanitized = pattern.sub(replacement, sanitized)
        return sanitized

    def filter(self, record: logging.LogRecord) -> bool:
        if isinstance(record.msg, str):
            record.msg = self.sanitize(record.msg)
        if record.args:
            if isinstance(record.args, tuple):
                record.args = tuple(
                    self.sanitize(arg) if isinstance(arg, str) else arg
                    for arg in record.args
                )
            elif isinstance(record.args, dict):
                record.args = {
                    k: self.sanitize(v) if isinstance(v, str) else v
                    for k, v in record.args.items()
                }
        return True


class RedactingFormatter(logging.Formatter):
    """Redact the fully formatted output, including tracebacks."""

    def format(self, record: logging.LogRecord) -> str:
        return SecretRedactingFilter.sanitize(super().format(record))


def configure_logging(level: str | None = None, log_file: str | None = None) -> logging.Logger:
    """Attach handlers to the package root logger exactly once."""
    root = logging.getLogger(ROOT_LOGGER_NAME)
    if getattr(root, "_pipeline_configured", False):
        return root

    level_name = (level or os.getenv("LOG_LEVEL", "INFO")).upper()
    root.setLevel(getattr(logging, level_name, logging.INFO))

    formatter = RedactingFormatter(fmt=_FORMAT, datefmt=_DATEFMT)

    stream_handler = logging.StreamHandler(sys.stdout)
    stream_handler.setFormatter(formatter)
    root.addHandler(stream_handler)

    target = log_file if log_file is not None else os.getenv("PIPELINE_LOG_FILE", "logs/pipeline.log")
    if target:
        try:
            path = Path(target)
            path.parent.mkdir(parents=True, exist_ok=True)
            file_handler = logging.FileHandler(path, encoding="utf-8")
            file_handler.setFormatter(formatter)
            root.addHandler(file_handler)
        except OSError as exc:
            root.warning(
                "Could not create log file %s; continuing with stdout logging",
                target,
                exc_info=exc,
            )

    root.propagate = False
    root._pipeline_configured = True  # type: ignore[attr-defined]
    return root


def setup_logger(name: str, level: str | None = None, log_file: str | None = None) -> logging.Logger:
    """Return a module logger; configuration happens once on the package root."""
    configure_logging(level=level, log_file=log_file)
    return logging.getLogger(name)
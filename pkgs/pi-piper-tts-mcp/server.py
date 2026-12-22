from __future__ import annotations

import hashlib
import os
import shutil
import subprocess
import tempfile
import threading
from pathlib import Path

# Nix provides this module through python3Packages.mcp.
from mcp.server.mcpserver import MCPServer  # type: ignore[reportMissingImports]

VOICE = "zh_CN-huayan-medium"
REVISION = "97f2183611472245675bc257b5849a85ad0e853e"
VOICE_ROOT = f"https://huggingface.co/rhasspy/piper-voices/resolve/{REVISION}/zh/zh_CN/huayan/medium"
FILES = {
    f"{VOICE}.onnx": (
        f"{VOICE_ROOT}/{VOICE}.onnx?download=true",
        "9929917bf8cabb26fd528ea44d3a6699c11e87317a14765312420be230be0f3d",
    ),
    f"{VOICE}.onnx.json": (
        f"{VOICE_ROOT}/{VOICE}.onnx.json?download=true",
        "d521dc45504a8ccc99e325822b35946dd701840bfb07e3dbb31a40929ed6a82b",
    ),
}

model_dir = Path(
    os.environ.get("PI_PIPER_MODEL_DIR", Path.home() / ".local/share/pi-tts/models")
).expanduser()
output_dir = Path(
    os.environ.get("PI_PIPER_OUTPUT_DIR", Path.home() / ".local/share/pi-tts/output")
).expanduser()
lock = threading.Lock()
mcp = MCPServer("local-piper-tts", version="1.0.0")


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def ensure_voice() -> Path:
    model_dir.mkdir(parents=True, exist_ok=True)
    for filename, (url, expected_hash) in FILES.items():
        target = model_dir / filename
        if target.is_file() and sha256(target) == expected_hash:
            continue

        temporary: Path | None = None
        try:
            with tempfile.NamedTemporaryFile(
                dir=model_dir, prefix=f".{filename}.", suffix=".part", delete=False
            ) as stream:
                temporary = Path(stream.name)

            curl = shutil.which("curl")
            if curl is None:
                raise RuntimeError("curl is not on PATH")
            result = subprocess.run(
                [
                    curl,
                    "--fail",
                    "--location",
                    "--silent",
                    "--show-error",
                    "--retry",
                    "2",
                    "--retry-all-errors",
                    "--connect-timeout",
                    "15",
                    "--max-time",
                    "90",
                    "--continue-at",
                    "-",
                    "--output",
                    str(temporary),
                    url,
                ],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.PIPE,
                timeout=300,
                check=False,
            )
            if result.returncode != 0:
                detail = result.stderr.decode("utf-8", errors="replace").strip()
                raise RuntimeError(detail or f"download failed for {filename}")
            if sha256(temporary) != expected_hash:
                raise RuntimeError(f"SHA-256 check failed for {filename}")
            os.replace(temporary, target)
        finally:
            if temporary is not None:
                temporary.unlink(missing_ok=True)
    return model_dir / f"{VOICE}.onnx"


@mcp.tool(
    description=(
        "Speak Chinese text aloud with the local Piper voice. By default this generates a WAV "
        "and plays it through the machine's audio output; the latest WAV is kept in the user's "
        "pi-tts data directory."
    )
)
def speak(text: str, play_audio: bool = True) -> str:
    text = text.strip()
    if not text:
        raise ValueError("text must not be empty")
    if len(text) > 5000:
        raise ValueError("text is too long for one speech request (maximum 5000 characters)")

    with lock:
        model = ensure_voice()
        output_dir.mkdir(parents=True, exist_ok=True)
        output = output_dir / "latest.wav"
        piper = shutil.which("piper")
        if piper is None:
            raise RuntimeError("piper-tts is not on PATH")

        temporary = output_dir / f".latest-{os.getpid()}.wav"
        try:
            result = subprocess.run(
                [piper, "--model", str(model), "--output_file", str(temporary)],
                input=text.encode("utf-8"),
                stdout=subprocess.DEVNULL,
                stderr=subprocess.PIPE,
                timeout=180,
                check=False,
            )
            if result.returncode != 0 or not temporary.is_file() or temporary.stat().st_size == 0:
                detail = result.stderr.decode("utf-8", errors="replace").strip()
                raise RuntimeError(detail or "Piper did not produce an audio file")
            os.replace(temporary, output)
        finally:
            temporary.unlink(missing_ok=True)

        if play_audio:
            player = shutil.which("pw-play")
            if player is None:
                return f"WAV saved to {output}; pw-play is unavailable, so it was not played."
            try:
                playback = subprocess.run(
                    [player, str(output)], capture_output=True, text=True, timeout=300, check=False
                )
            except (OSError, subprocess.SubprocessError) as error:
                return f"WAV saved to {output}, but playback failed: {error}"
            if playback.returncode != 0:
                detail = playback.stderr.strip() or playback.stdout.strip()
                detail = detail or f"exit code {playback.returncode}"
                return f"WAV saved to {output}, but playback failed: {detail}"
            return f"Spoken with {VOICE}; WAV saved to {output}."

        return f"Speech synthesized with {VOICE}; WAV saved to {output} (playback skipped)."


if __name__ == "__main__":
    mcp.run(transport="stdio")

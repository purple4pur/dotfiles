# video2av1 reference

[video2av1](../scripts/executable_video2av1) converts one video to AV1 video with AAC audio. It also writes a report about size and bitrate.
Chezmoi deploys the script as `~/scripts/video2av1`.

## Requirements

- Python 3.11 or newer as `python3`. An older Python stops at the first lines and prints the version requirement.
- `ffmpeg` with the `libsvtav1` encoder, `ffprobe`, and `nice`.
- `ssh` for a remote encode. See [Remote encode](#remote-encode) for the host requirements.
- `ffmpeg` with `libx264` on this machine for `--benchmark`.

## Usage

```bash
video2av1 [--host HOST [--remote-ffmpeg CMD]] FILE
video2av1 [--host HOST [--remote-ffmpeg CMD]] --self-test
video2av1 [--host HOST [--remote-ffmpeg CMD]] --benchmark
```

`FILE`, `--self-test`, and `--benchmark` are exclusive. Give exactly one.

| Argument | Effect |
| --- | --- |
| `FILE` | Convert this file. The path must resolve inside the current directory. |
| `--host HOST` | Encode on the ssh host `HOST`. The default is `$VIDEO2AV1_HOST`. An empty value selects a local encode. |
| `--remote-ffmpeg CMD` | Run `CMD` as ffmpeg on the host. The default is `$VIDEO2AV1_REMOTE_FFMPEG`, then `ffmpeg`. The flag needs a host. Without a host, the script stops with exit code 2. |
| `--self-test` | Convert generated clips and check the output shape. |
| `--benchmark` | Time five full conversions each of generated 15 s H.264 clips. |

For a file name that starts with `-`, use `./NAME` or `-- NAME`.

## Conversion settings

| Item | Setting |
| --- | --- |
| Video encoder | `libsvtav1`, preset 10, CRF 34, 8-bit `yuv420p` |
| Frame rate | Source rate, with a limit of 30 fps. A source with no known rate gets 30 fps. |
| Size | The long side fits in 1440 pixels and the short side fits in 810 pixels. The aspect ratio stays. Each side is even. The script does not upscale. |
| Audio | The first audio stream becomes AAC at 128 kb/s. A source without audio gives an output without audio. |
| Other streams | The script drops them. Subtitles, data streams, and other audio and video streams do not go to the output. |
| Container | MP4 with `faststart`, so playback can start before the full download. |
| Priority | A local encode runs at `nice -n 19` with the default thread count of the encoder. |

The script skips cover art when it selects the video stream. An audio file with cover art thus has no video stream, and the script stops with an error.

## Output files

For the input `DIR/NAME.EXT`, the script writes these files below the current directory:

- `video2av1_output/DIR/NAME.av1.mp4`: the converted video.
- `video2av1_output/DIR/NAME.av1.mp4.report.txt`: the report.

The stem drops the last extension only. Thus `clip.mov` and `clip.mp4` in one directory share one output name.

The script refuses to run when the output video exists. It encodes into a temporary part file, `NAME.av1.part.PID.mp4`, and deletes that file after a failure. After a successful encode, it moves the part file to the output name. When the output file appears during the encode, the script keeps the part file and prints its path.

## Report

The report has one line for each label. This example shows the format:

```text
video2av1 report
Source:  clips/talk.mkv -> video2av1_output/clips/talk.av1.mp4
Video:   1920x1080 @ 60 fps (h264) -> 1440x810 @ 30 fps (av1)
Changes: downscaled 0.75x, fps capped 60 -> 30
Audio:   opus -> aac 128k
Encoder: libsvtav1 preset 10, CRF 34 | local, nice 19
Input:   812 MiB | 11.4 Mb/s
Output:  96.3 MiB | 1.4 Mb/s
Saved:   716 MiB (88.1%) | 10.0 Mb/s (88.1%)
Time:    4m 12s (2.4x realtime) | 2026-12-18T10:41-0500
```

The script calculates both bitrates from the file size and the container duration. Thus the input and output values use the same measure.
`Changes` shows `none (already within caps)` when the source size and frame rate are already within the limits.

## Progress output

When stderr is a terminal, the script shows one progress bar that it updates in place:

```text
 42.3% [#####-------] 1:23/3:20  45.0 fps  1.52x  ETA 1m 10s
```

On a narrow terminal, the bar disappears first. Then the fields go in this order: fps, speed, and media time. The percent and the ETA stay. Encoder warnings show above the bar.

When stderr is not a terminal, the script prints one `Progress:` line at each 5% step. It also passes the full information log of the encoder. The self-test and the benchmark read the SVT-AV1 level of parallelism from that log.

## Remote encode

With `--host HOST` or `VIDEO2AV1_HOST`, the encode runs on `HOST`. The host needs:

- `ffmpeg` with `libsvtav1`. To use a different command, give `--remote-ffmpeg CMD` or set `VIDEO2AV1_REMOTE_FFMPEG`.
- `nice`.
- Key-based ssh authentication. The script uses `BatchMode=yes`, so ssh does not ask for a password.

The script checks the host before the encode starts. Then it runs a pipe with three stages:

1. This machine copies the first video and audio streams into a Matroska stream. It copies the audio when Matroska can store the codec. Otherwise it converts the audio to FLAC.
2. `HOST` encodes the stream with the [conversion settings](#conversion-settings) and sends Matroska back.
3. This machine copies the result into a `faststart` MP4.

The video upload thus stays near the source bitrate. The remote pipe can shift the container start times by one frame. It can also add one audio priming frame. The measured content offset is about 12 ms.

Put ssh transport settings, such as a port or an identity file, in `~/.ssh/config`.

### Windows ffmpeg through WSL

A WSL host can run the Windows `ffmpeg.exe`. The remote stage uses only pipes, so `ffmpeg.exe` gets no Linux file paths.

WSL does not give Linux environment variables to Windows programs. It gives only the variables that `WSLENV` names. Without `SVT_LOG`, `ffmpeg.exe` prints the SVT-AV1 information log above the progress bar.

1. On the host, create `/usr/local/bin/ffmpeg-win` with this content. Change the `ffmpeg.exe` path to your path.

   ```sh
   #!/bin/sh
   # Add SVT_LOG to WSLENV and keep the entries that WSLENV already has.
   export WSLENV="SVT_LOG${WSLENV:+:$WSLENV}"
   exec "/mnt/c/ffmpeg/bin/ffmpeg.exe" "$@"
   ```

2. Make the wrapper executable:

   ```bash
   sudo chmod +x /usr/local/bin/ffmpeg-win
   ```

3. On this machine, make sure that the host can start the wrapper through ssh:

   ```bash
   ssh HOST ffmpeg-win -hide_banner -version
   ```

   The command prints the ffmpeg version. Some WSL setups cannot start Windows programs from an ssh session. In that case, the command fails.

4. Encode with the wrapper:

   ```bash
   video2av1 --host HOST --remote-ffmpeg ffmpeg-win FILE
   ```

`nice -n 19` changes the priority of the WSL process only. The Windows `ffmpeg.exe` process keeps the normal priority.

## Self-test

`--self-test` generates three 1 s MPEG-4 clips in a temporary directory and converts each one with the script:

| Clip | Source | Expected output |
| --- | --- | --- |
| `input.mp4` | 1920x1080, 30 fps, with audio | 1440x810, audio present, complete report |
| `portrait.mp4` | 1080x1920, 30 fps | 810x1440 |
| `fast.mp4` | 1920x1080, 60 fps | 30 fps |

The self-test also fails on an encoder option error or a report value of `inf` or `nan`. With a host, it checks that the remote path ran. The last line starts with `Self-test OK` after a pass.

## Benchmark

`--benchmark` generates two 15 s H.264 clips with AAC audio once: `1080p60` at 1920x1080 and 60 fps, and `4k30` at 3840x2160 and 30 fps. Then it converts each clip five times from the same source and prints a table:

| Column | Meaning |
| --- | --- |
| `Clip` | The clip name. |
| `Output` | The output size and frame rate. |
| `Runs` | The number of timed conversions. |
| `Time median (min-max)` | The median wall time of the full script runs, with the shortest and longest times. Each run covers probe, encode, ssh transfer, move, and report. Clip generation and output cleanup are not part of it. |
| `Mean +/- SD` | The mean wall time and standard deviation of the runs. |
| `Speed` | Media seconds for each wall second at the median time. |
| `Enc fps` | Output frames for each wall second at the median time, after the 30 fps limit. |
| `Size` | The median output file size, with the range when the runs differ. |
| `Bitrate` | The median output bitrate, with the range when the runs differ. |
| `LP` | The SVT-AV1 level of parallelism, or `?` when the log does not show it. |

## Exit codes

| Code | Cause |
| --- | --- |
| 0 | Success. |
| 1 | An error, for example a missing command, a bad input, an encode failure, or a self-test failure. |
| 2 | Bad command-line arguments. |
| 3 | The encode succeeded, but the script could not write the report. |
| 130 | Ctrl-C. |
| 143 | `SIGTERM`. |

After an interrupt, the script stops all encoder processes and deletes the part file.

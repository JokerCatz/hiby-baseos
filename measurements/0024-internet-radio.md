# 0024 — internet radio: what it costs, and why there is no HTTPS

- Date: 2026-09-21
- Device: R3 Pro II, over the Wi-Fi measured in 0023
- Why: internet radio was the one thing Wi-Fi was wanted for. This is what it cost to build and what it
  costs to run.
- Agent: Claude Code.

## It runs at 5 % of one core and 1.4 MB

Forty seconds of a 128 kbit/s station, decoded and written to the DAC on the device:

| | |
|---|---|
| wall time vs audio produced | 40 s → 40.3 s (**ratio 1.007**) |
| writes to the DAC | 434, **0 errors** |
| buffer under 10 % | **0 of 434 reads** |
| CPU | 122 ticks over 25 s = **4.9 % of one core** |
| RSS while streaming | **1460 kB**, unchanged over 25 s |
| MemAvailable, idle → streaming | 31992 → 31292 kB (~700 kB, most of it socket buffers) |
| connecting | 1.22 s on the device, 0.63–2.71 s across five stations |

The ratio is the number that matters. At 1.007 the DAC is setting the pace and the network is keeping
ahead of it, which is what a buffer that never dropped below 10 % also says. This confirms the project's
working model again: **CPU is the cheap one**. Five per cent of a single-core MIPS decodes a
station; the scarce things - ROM and RAM - it barely touches.

## It cost 139 KB of ROM

Stripped target binary, built either side of the change:

```
2051012  before
2193152  after       +142140 bytes (+139 KB)
```

That is 2.3 % of the 5.79 MiB free on the partition, and it buys the HTTP client, ICY metadata, the
buffer, the station list, the page, and the tests.

## Which is exactly why there is no HTTPS

A TLS stack plus a CA bundle is several hundred kilobytes - two to four times what the entire feature
cost - and this device makes it worse than that:

- the binary is **statically linked**, because the device's glibc is 2.22 and ours is not, so it cannot
  use the `libssl.so.1.1` that is sitting in `/usr/lib`;
- there is **no CA store on the machine** (`/etc/ssl/certs` is empty), so a TLS stack would also need a
  certificate bundle shipped and maintained;
- `busybox wget` has no TLS either, and there is no `openssl` binary to lean on.

Five stations were checked over plain HTTP - SomaFM ×2, Radio Paradise, KEXP, FIP - and all five
connected and decoded. An `https://` URL is refused with a sentence that says why, rather than failing
as something obscure.

## DNS is written out rather than called

`getaddrinfo` **works** from the static binary on this device - it resolved on the first try - but it
works by `dlopen`ing the device's `libnss_dns-2.22.so` into a binary built against a much newer glibc.
That is not something to put under the thread feeding the DAC. It also has no timeout: a nameserver
that does not answer blocks for half a minute.

So `stream.c` sends its own A query to the nameservers in `/etc/resolv.conf` with a timeout we chose,
and falls back to `getaddrinfo` only if that returns nothing.

## Things the air taught us that guessing would not have

- **Icecast bursts on connect.** A station sends a few hundred kilobytes as fast as the link will carry
  it before settling into real time - 379 KB in the first 8 s. The buffer is full almost immediately,
  which is free protection against the first hiccup, and it means a bigger buffer buys nothing.
- **`icy-metaint` varies wildly**: 45000, 16000 and 4096 across four stations. It has to be read, not
  assumed.
- **302 redirects are normal.** One of the five hosts answers every request with a redirect to a
  token-bearing URL on another host.
- **AAC is out there.** One station served `audio/aac`. There is no AAC decoder here, so it says so.
- **Retrying the first connect is wrong.** Reconnection exists for a stream that was working and
  dropped. Applying it to the first attempt made "cannot find that host" take ten seconds to say,
  while someone watched the word "Connecting". It now answers in 0.0 s.

## Conclusions

- Internet radio works on this device at a cost that does not threaten anything: 5 % CPU, 1.4 MB
  resident, 139 KB of ROM.
- HTTPS is **out**, on measured grounds, and the limitation is stated where people will meet it.
- Stations live in `<card>/baseos/stations.txt`, not in the binary.

## Surprises / new questions

- **Q-053** An AAC decoder module would open up the stations that are AAC-only. The module protocol
  already hands a decoder its input on stdin, so a stream would fit it - but module selection is by
  file extension today and a stream has a Content-Type instead.
- **Q-054** Nothing yet reconnects a station after the Wi-Fi itself drops and returns; the stream's own
  retry only covers the connection, not the interface underneath it.

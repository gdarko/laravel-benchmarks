# Laravel benchmarks: Rust, Go and PHP

The same small application written three times, in [Laravel Rust](https://laravel.com/rust)
(0.1.4), [Laravel Go](https://laravel.com/go) (0.1.0) and Laravel 13 on PHP 8.5, measured on
identical hardware against the same Postgres server and data. Both new frameworks are pre-1.0.

The write-up is
[Benchmarking Laravel Rust and Laravel Go against Laravel on PHP](https://darkog.com/blog/benchmarking-laravel-rust-and-go-against-laravel-on-php).

- `apps/rust/` is the official `laravel/rust` skeleton with a `Post` model, five endpoints and
  two Jinja views.
- `apps/go/` is the official `laravel/go` skeleton with the same model, endpoints and two
  `html/template` views, which are embedded in the binary.
- `apps/php/` is a stock `laravel new` application with the same model, endpoints and the
  equivalent Blade views.

Rust and Go each run as a single binary. The PHP application runs three ways, so the results
separate what the PHP server contributes from what the framework does:

| Stack | What it is |
|---|---|
| `rust` | The release binary, run as the deployment guide describes |
| `go` | The `go build` binary, run as the deployment guide describes |
| `php-octane` | Laravel Octane on FrankenPHP in worker mode: the app boots once per worker |
| `php-frankenphp` | FrankenPHP in classic mode: no Octane, the app boots on every request |
| `php-fpm` | nginx and PHP-FPM, the classic setup: the app boots on every request |

All PHP stacks run with opcache on, timestamp validation off, and `php artisan optimize`.

All three skeletons keep sessions in the database by default. Here all three run with
`SESSION_DRIVER=cookie`, so the `page` endpoint makes no extra queries for its session.

## Endpoints

| Name | Route | Work |
|---|---|---|
| hello | `GET /api/hello` | Returns a constant JSON object. Framework overhead only. |
| post | `GET /api/posts/{id}` | Finds one post by primary key (random id) and returns it as JSON. |
| list | `GET /api/posts` | The 20 newest posts with their authors eager loaded (two queries), as JSON. |
| vote | `POST /api/posts/{id}/vote` | Loads a post (random id) and atomically increments its `votes`. |
| page | `GET /posts` | The `list` query rendered through a layout and a view, with sessions and CSRF. |

Each framework creates its schema with its own migrations. `bench/seed.sql` then loads the same
1,000 users and 10,000 posts into each of the three databases.

## Results

Requests per second with default settings, the median of three 30 s runs at 64 connections:

| Endpoint | rust | go | php-octane | php-frankenphp | php-fpm |
|---|---:|---:|---:|---:|---:|
| hello | 58,231 | 44,587 | 3,371 | 1,437 | 1,697 |
| post | 25,601 | 20,828 | 1,943 | 358 | 424 |
| list | 9,436 | 4,920 | 425 | 214 | 250 |
| vote | 8,599 | 7,156 | 1,487 | 342 | 413 |
| page | 5,743 | 3,474 | 866 | 286 | 336 |

<img src="results/charts/throughput-stock.png" width="640" alt="Requests per second with default settings, five stacks on five endpoints">

The rest is in `results/`:

- `stock/summary.md` and `tuned/summary.md`: throughput, latency and CPU at a fixed rate, memory
  and cold starts
- `charts/`: the throughput and memory charts for both tiers
- `raw/`: every oha report and cgroup sample log, including the tuning sweep
- `hosts.txt` and `full-run.log`: the hardware and the console output of the published run

## Hosts

The benchmark needs three Linux hosts from any provider (or bare metal), reachable over SSH,
on a network where they can reach each other:

| Host | Minimum | Role |
|---|---|---|
| app | 4 **dedicated** vCPU, 8 GB | Runs one stack at a time, with host networking |
| db | 4 vCPU, 8 GB | Postgres 18 |
| load | 8+ vCPU | Runs [oha](https://github.com/hatoo/oha); must have CPU to spare |

- Use dedicated (not shared or burstable) vCPUs for the app host. Shared vCPUs make runs
  depend on neighbors, and burstable instances throttle part-way through a run.
- Put all three in one region, ideally on a private network. Postgres listens only on `DB_IP`
  and uses trivial credentials, so either use a private address or firewall port 5432 so only
  the app host can reach it.
- Each host needs Ubuntu 22.04+ or Debian 12+ with cgroup v2 (the default on both), and SSH as
  root or as a user with passwordless sudo. `bench/deploy.sh` installs Docker from Docker's
  own repository, sets the network sysctls, and does the rest.
- Keep the load host big enough that it never limits the result. While a run is going, check it
  stays well under full CPU; if it doesn't, the numbers are measuring the load generator.

The published numbers came from Hetzner Cloud (app and db on CCX23, 4 dedicated AMD EPYC vCPU;
load on CPX62, 16 vCPU), and `infra/hetzner/` creates and deletes that setup with the `hcloud`
CLI. That script is an example; nothing else in the repository depends on Hetzner.

The app host's container is sampled twice a second straight from its cgroup: CPU time and memory
(`memory.current` minus inactive page cache, the figure `docker stats` reports).

## Running it

```shell
git clone https://github.com/gdarko/laravel-benchmarks.git && cd laravel-benchmarks
cp .env.hosts.example .env.hosts   # three SSH targets plus the app and db addresses
bench/deploy.sh                    # provision, sync, build images, migrate, seed
bench/full.sh                      # stock + tuned, throughput, fixed rate, cold start (~2h20m)
bench/charts.py stock tuned        # PNG charts into results/charts
```

On Hetzner, `SSH_KEY=<your hcloud key> infra/hetzner/up.sh` writes `.env.hosts` for you, and
`infra/hetzner/down.sh` deletes the servers, network and firewall afterwards.

The local machine needs SSH, rsync and Python 3; charts also need Google Chrome and ImageMagick.

`LOCAL=1 bench/run.sh throughput` runs the whole harness on one machine with
`compose.local.yaml`. Use it to check the harness works; the numbers mean nothing.

### Modes

- `throughput`: closed loop, 64 connections, a 10 s warm-up, then 3 × 30 s runs per endpoint.
  Reported figures are the median run.
- `rate`: a fixed request rate per endpoint (`bench/rates.env`), latency-corrected, so every
  stack does the same work and latency, CPU and memory are compared at equal load.
- `coldstart`: `docker start` to the first successful database-backed response, 10 times.

oha runs with `--disable-compression` in every mode. Octane's built-in Caddyfile compresses
responses (`encode zstd br gzip`) and the other stacks do not, so without it Octane alone would
be compressing every response. Octane's first run, with compression on, is kept in
`results/raw/octane-compressed`; it moved Octane's numbers by less than 10% either way.

### Tuning knobs

The `stock` tier uses defaults. The `tuned` tier uses the best value each stack got in a short
sweep (`results/raw/sweep`). The sweep was one 30 s run per setting on two or three endpoints.
Octane's tuned pair, 16 workers with the JIT, was not swept together: each won on its own.

| Knob | Stack | Default | Tuned |
|---|---|---|---|
| `FPM_CHILDREN` | php-fpm | 4 × vCPU | 16 (the same as the default on 4 vCPU) |
| `DB_PERSISTENT` | php-fpm, php-frankenphp | off | on |
| `PHP_JIT` | all PHP | off | `tracing` |
| `OCTANE_WORKERS` | php-octane | `auto` (FrankenPHP's default, 2 × vCPU) | 16 |
| `FRANKENPHP_THREADS` | php-frankenphp | 2 × vCPU | 16 |
| `RUST_DB_MAX_CONNECTIONS` | rust | 10 | 64 |
| `GO_DB_MAX_CONNECTIONS` | go | 10 | 64 |

### Versions

The frameworks are locked: Laravel Rust 0.1.4 (`apps/rust/Cargo.lock`), Laravel Go 0.1.0
(`apps/go/go.mod`), Laravel 13.45.0 and Octane 2.26.0 (`apps/php/composer.lock`).

The base images are moving tags (`rust:1.100-bookworm`, `golang:1.27-bookworm`, `php:8.5-fpm`,
`dunglas/frankenphp:1-php8.5`, `postgres:18`) and oha is `latest`, so a later run gets newer
patch releases. The published run was built and measured on 2 December 2026. Set `OHA_IMAGE` to
pin oha for `bench/run.sh`.

## License

MIT, see `LICENSE`. The three applications start from Laravel's MIT-licensed skeletons.

[![add-on registry](https://img.shields.io/badge/DDEV-Add--on_Registry-blue)](https://addons.ddev.com)
[![tests](https://github.com/amateescu/ddev-drupal-dev/actions/workflows/tests.yml/badge.svg?branch=main)](https://github.com/amateescu/ddev-drupal-dev/actions/workflows/tests.yml?query=branch%3Amain)
[![last commit](https://img.shields.io/github/last-commit/amateescu/ddev-drupal-dev)](https://github.com/amateescu/ddev-drupal-dev/commits)
[![release](https://img.shields.io/github/v/release/amateescu/ddev-drupal-dev)](https://github.com/amateescu/ddev-drupal-dev/releases/latest)

# DDEV Drupal Dev

A DDEV add-on for working on Drupal core and contrib modules together, using a core git checkout as the project root.

Other add-ons target either core or contrib in isolation. This one is for when you need both: developing a contrib module against the latest core, fixing a core bug that affects contrib, or running contrib tests on a core patch.

Extra dependencies (contrib modules, Drush, dev tools) are managed through a `composer.local.json` overlay, keeping core's `composer.json` and `composer.lock` untouched.

The full documentation is at **https://amateescu.github.io/ddev-drupal-dev/**.

## Installation

Clone Drupal core and configure DDEV to use it as the project root:

```bash
git clone https://git.drupalcode.org/project/drupal.git drupal-dev
cd drupal-dev
ddev config --project-type=drupal12
ddev start
```

Then install the add-on:

```bash
ddev add-on get amateescu/ddev-drupal-dev
ddev restart
ddev composer install
```

## Working on contrib modules

Use `ddev add-module` to clone a contrib module for development:

```bash
ddev add-module token
ddev add-module token 2.0.x     # specific branch
ddev add-module --https token   # or use HTTPS (no push access)
```

The clone runs on your host, so it uses your host SSH keys directly; no `ddev auth ssh` needed.

This clones the module into `modules/contrib/`, registers it as a path repository in `composer.local.json`, and runs `composer require`, all in one step.

The module is a preserved git checkout. Composer detects the `.git` directory and skips re-downloading it. Its dependencies are resolved through the overlay, keeping core's files untouched.

You can work on multiple modules this way; each gets its own git checkout that you can commit and push to independently.

The overlay includes [composer-drupal-lenient](https://github.com/mglaman/composer-drupal-lenient), so contrib modules that don't yet declare compatibility with your core version (e.g. working on `main`/12.x-dev with a module that only supports `^11`) will still install.

### Commit identity

To commit to drupal.org projects with a different name or email from your global git config, such as your drupal.org no-reply address, export these in your `~/.bashrc` or `~/.zshrc`:

```bash
export DRUPAL_DEV_GIT_NAME="Jane Doe"
export DRUPAL_DEV_GIT_EMAIL="12345-jane@users.noreply.drupalcode.org"
```

`ddev add-module` sets them as `user.name` and `user.email` in the config of each new clone. You can set just one of them; git uses the global value for the other. Checkouts that already exist, including core, keep their config. Set the identity there with `git config user.email <email>`.

### Switching branches

Switch a module to another branch and update its Composer constraint in one step:

```bash
ddev switch token 2.0.x
```

A branch you checked out weeks ago is behind by now. Add `--pull` to fetch it
and fast-forward before Composer runs:

```bash
ddev switch --pull token 2.0.x
```

If you switched the branch yourself (for example from your IDE), re-sync the
constraint without touching the checkout:

```bash
cd modules/contrib/token && git checkout 2.0.x && cd -
ddev update-module token
```

### Removing a contrib module

```bash
ddev remove-module token
```

This removes the composer requirement, unsets the path repository, and deletes the cloned directory. It will abort if the module has uncommitted changes.

### Installing a contrib module without cloning

If you just need a module as a dependency (not for active development), require it directly:

```bash
ddev composer require drupal/pathauto
```

## Working on core

Core's `composer.json` and `composer.lock` are never modified by the overlay. You work on core normally: edit files, run tests, commit, create patches.

### Switching core branches

When you move core to another branch, its `composer.json` may differ, so the overlay needs a re-solve:

```bash
ddev switch core 11.x
```

This runs `git switch`, syncs the container, and runs `ddev composer update`. The equivalent by hand is `git switch 11.x && ddev composer update`.

`--pull` fetches the branch and fast-forwards it first, so the update resolves against the code that is on drupal.org today rather than whatever your last checkout left behind:

```bash
ddev switch --pull core 11.x
```

The branch is only fast-forwarded. If yours and the remote's have diverged, the checkout is left where it is, with a note on how to see what differs, and the rest of the command still runs.

Branches that don't exist locally yet are created from the canonical drupal.org repository. Issue fork remotes carry the same branch names, so a plain `git switch 11.x` fails with "matched multiple remote tracking branches" once you have a few forks fetched; `ddev switch` picks the project repository instead. This works the same way for contrib modules.

## Merge requests

Checking out someone's merge request by hand means finding the issue fork, adding it as a remote, fetching, checking out the branch and re-solving the overlay. `ddev mr` does all of it:

```bash
ddev mr core 16853      # a merge request number
ddev mr core 3563677    # an issue number, resolved to its merge request
ddev mr token 136       # a contrib module's merge request
ddev mr https://git.drupalcode.org/project/drupal/-/merge_requests/16853
ddev mr https://www.drupal.org/project/drupal/issues/3563677    # or the issue page
```

A module that isn't cloned yet is added with `ddev add-module` first, on the branch the merge request targets. If the module's directory exists but isn't a git checkout, the command stops. Remove the module with `ddev remove-module` first.

For core it ends in `ddev composer update`, which is what clears the "package is in the lock file as 11.x-dev but that does not satisfy your constraint 12.x-dev" failure you get from `ddev composer install` after switching between major branches by hand. For a contrib module the constraint follows the branch the merge request targets.

The branch tracks the fork, so a plain `git push` updates the merge request. Pass `--https` for a remote you cannot push to.

`core` means whichever project is at the root, read from its remotes, so a distribution checkout works too. The fork remote is set up to track only the merge request branch, so a fork's copies of `11.x` and `main` stay out of your branch list.

## Reproducing core's exact dependency versions

When reproducing a core bug or validating a patch, you sometimes need the same resolved dependency versions as core's `composer.lock`. By default the overlay's solver runs fresh, so shared packages (Symfony, Guzzle, etc.) may resolve to newer versions than core recorded.

Enable pinning to keep every shared package at core's locked version:

```json
{
    "extra": {
        "drupal-dev": {
            "pin-core-lock": true
        }
    }
}
```

Then `ddev composer update` to re-solve with pinning applied. Packages that appear in core's `composer.lock` are pinned to the exact version (and commit SHA, for dev refs); overlay-only packages resolve normally. Subsequent `ddev composer install` runs replay the pinned `composer.local.lock` unchanged.

Pinning affects the solve step, so after enabling (or disabling) the flag you need to run `ddev composer update` once to regenerate `composer.local.lock`. Core's lock is re-read on every solve, so there is no separate refresh step.

Disable it by setting the flag to `false` or removing the key, then `ddev composer update`.

## Running tests

Tests run against your project's configured database by default. Use `--db` to switch:

```bash
ddev phpunit core/modules/node                  # project database (default)
ddev phpunit --db=sqlite core/modules/node      # SQLite, in memory
ddev phpunit --db=pgsql core/modules/node       # PostgreSQL
ddev phpunit --db=mariadb core/modules/node     # MariaDB
ddev phpunit --memory core/modules/node         # project database type, in memory (needs the testdb profile)
ddev phpunit modules/contrib/token              # contrib module tests
```

Test paths are relative to the directory you run the command from, so inside a module you can leave out the module's own path:

```bash
cd modules/contrib/token
ddev phpunit tests/src/Kernel
```

For MariaDB on a project whose database is MySQL or PostgreSQL, add a second database container from the example the add-on installs, then set its image tag to the MariaDB version you want to test:

```bash
sed '/^#ddev-generated$/d' .ddev/drupal-dev/docker-compose.mariadb.yaml.example > .ddev/docker-compose.mariadb.yaml
ddev restart
```

On a project whose database is MariaDB, `--db=mariadb` uses the project database and needs no extra container. The separate MariaDB container keeps its data in memory; a copy made before that change keeps it on disk until you copy the example again.

For MySQL on a project whose database is MariaDB or PostgreSQL, do the same with `.ddev/drupal-dev/docker-compose.mysql.yaml.example`, copied to `.ddev/docker-compose.mysql.yaml`. For PostgreSQL on a MySQL or MariaDB project, use `.ddev/drupal-dev/docker-compose.postgres.yaml.example`, copied to `.ddev/docker-compose.postgres.yaml`. Both keep their data in memory.

### Faster runs: database in memory

Kernel and functional tests spend most of their time creating and dropping tables. The add-on includes a second database container, testdb, that keeps its data in memory, which makes a typical kernel test class about three times faster. It runs the same database server as the project database, MySQL, MariaDB or PostgreSQL, and the project database doesn't get any test tables.

testdb is behind a Docker Compose profile. Turn it on to keep it running for the project, or start it until the next restart:

```bash
ddev dotenv set .ddev/.env --compose-profiles=testdb && ddev restart
ddev start --profiles=testdb
```

While testdb runs, `ddev phpunit` uses it by default, and `--no-memory` runs on the project database. `--memory` asks for it explicitly and says how to start it when it isn't running. With `--db` for another database type, `--memory` uses the separate container above for that type, and fails when that container keeps its data on disk. SQLite is in memory unless you pass `--no-memory`, and needs no setup. The data is gone on every restart, and memory use is capped at 1 GB per container and 256 MB for SQLite. See [Running tests](https://amateescu.github.io/ddev-drupal-dev/guides/testing/#faster-runs-database-in-memory) for details.

## Code quality checks

PHPStan, PHP CodeSniffer and cspell run with the configuration of the project being checked, or a default one when the project has none:

```bash
ddev phpstan core/modules/node         # PHPStan on specific paths
ddev phpstan modules/contrib/token     # the module's own configuration, if it has one
ddev phpstan                           # full analysis with core's baseline, from the project root
ddev phpcs core/modules/node           # coding standard checks
ddev phpcs                             # whole codebase, from the project root
ddev cspell core/modules/node/**       # spell checking (globs)
ddev cspell                            # whole codebase, from the project root
```

`ddev cspell` needs core's node dependencies: `ddev exec 'corepack enable && cd core && yarn install'`.

Paths and globs are relative to the directory you run the command from. Without any, a command checks that directory, and from the project root that is the whole codebase:

```bash
cd modules/contrib/token
ddev phpstan                           # the module
ddev phpcs src                         # the module's src directory
```

Each command takes the nearest configuration in the checked path or a parent directory, the same way contrib CI picks one up: `phpstan.neon`, `phpstan.neon.dist` or `phpstan.dist.neon` for PHPStan, `.phpcs.xml`, `phpcs.xml`, `.phpcs.xml.dist` or `phpcs.xml.dist` for PHP CodeSniffer, and `.cspell.json`, `cspell.json` or any of the other names cspell itself looks for. Paths belonging to several projects are checked one project at a time.

A contrib project (one with a `.gitlab-ci.yml`) is checked the way contrib CI checks it:

- Without a configuration of its own, it gets the default configuration contrib CI uses. That differs from core's: contrib CI's PHP CodeSniffer standard is the full `Drupal` ruleset, where core's skips some rules, such as the line length check in tests. Contrib CI's PHPStan configuration runs at level 0 and adds the project's baseline (`phpstan-baseline.neon`, or whatever `_PHPSTAN_BASELINE_FILENAME` names), where core's runs at level 1 with rules that only core uses. Contrib CI's cspell configuration flags fewer words than core's.
- PHPStan runs at the level `_PHPSTAN_LEVEL` names, if the project sets it.
- cspell gets what contrib CI adds to every project's configuration: the words in `_CSPELL_WORDS`, the module names and a few common words, the flagged words in `_CSPELL_FLAGWORDS`, core's dictionaries and the project dictionary (`.cspell-project-words.txt`, or whatever `_CSPELL_DICTIONARY` names). It also skips the paths in `_CSPELL_IGNORE_PATHS` and, unless `_CSPELL_IGNORE_STANDARD_FILES` is `0`, files such as `composer.json` and `CHANGELOG.txt`.

Everything else without a configuration of its own falls back to core's. `_PHPCS_EXTRA`, `_PHPSTAN_EXTRA` and `_CSPELL_EXTRA` are not applied.

`ddev phpstan` analyses against the PHP version core declares in `config.platform`, not the container's runtime version, so results match what core's CI reports.

### Mago

`ddev mago` runs [Mago](https://mago.carthage.software) with the nearest `mago.toml` in the checked path or a parent directory. Install it with `ddev composer require --dev carthage-software/mago "drupal/mago:^1.0@alpha"`.

```bash
ddev mago lint modules/contrib/token   # the module's own mago.toml
cd modules/contrib/token
ddev mago analyze                      # what the module's mago.toml lists
```

A contrib project's `mago.toml` that extends `vendor/drupal/mago/drupal.mago.toml` is written for contrib CI, where Composer installs into the project's directory. `ddev mago` makes it work inside the site without changing it. See [Mago](https://amateescu.github.io/ddev-drupal-dev/guides/code-quality/#mago) for details.

### Checking a change before committing

`ddev commit-code-check` runs core's own `core/scripts/dev/commit-code-check.sh`, which checks *only the files you changed* with cspell, PHPCS, PHPStan, ESLint, Stylelint and a few file checks (file modes, no `vendor/` or `core/node_modules/` changes):

```bash
ddev commit-code-check                 # modified and untracked files in the working directory
ddev commit-code-check --cached        # staged files only
ddev commit-code-check --branch 11.x   # everything your branch changed compared to 11.x
ddev commit-code-check --memory-unlimited   # bypass the PHP memory limit
```

There has to be something to check: on a clean checkout it prints "There are no files to check" and stops. The spelling and JavaScript checks run through yarn, so the first run installs core's node dependencies, which takes a few minutes.

## Adding other packages

Any package can be added through the overlay:

```bash
ddev composer require drush/drush
ddev composer require --dev phpstan/phpstan
```

## Working from the host

Inside DDEV, `ddev composer` always uses the overlay automatically. On the host, bare `composer`, `drush` and `php` will bypass DDEV. To prevent that, use one of these options:

### Shell helpers (recommended)

The add-on includes a shell helpers script that wraps `composer`, `drush`, `php`, `phpunit` and `dr`, automatically delegating to DDEV when you're inside a DDEV project and falling back to the host binary otherwise.

Add this to your `~/.bashrc` or `~/.zshrc`:

```bash
source /path/to/your/project/.ddev/drupal-dev/shell-helpers.sh
```

### direnv

An `.envrc` file is created during installation. If you have [direnv](https://direnv.net/docs/installation.html) installed, run:

```bash
direnv allow
```

This sets the `COMPOSER` env var on the host so that running `composer` directly on the host uses the overlay. Note that direnv cannot export shell functions, so you still need the shell helpers above for `composer`, `drush`, `php`, `phpunit` and `dr` delegation.

## Command reference

| Command | Description |
| ------- | ----------- |
| `ddev phpunit [path]` | Run PHPUnit tests |
| `ddev phpstan [paths]` | Run PHPStan with the configuration of the checked project |
| `ddev phpcs [paths]` | Run PHP CodeSniffer with the standard of the checked project |
| `ddev mago [command] [paths]` | Run Mago with the configuration of the checked project |
| `ddev cspell [globs]` | Run cspell with the configuration and words of the checked project |
| `ddev commit-code-check [flags]` | Run core's pre-commit checks on your changed files |
| `ddev add-module <name>` | Clone a contrib module for development |
| `ddev switch [--pull] <project> <branch>` | Switch core or a module to a branch and update dependencies |
| `ddev mr <project> <number>` | Check out a merge request branch and update dependencies |
| `ddev update-module <name>` | Update composer constraint after switching a module's branch |
| `ddev remove-module <name>` | Remove a previously cloned contrib module |

With DDEV's [shell completion](https://docs.ddev.com/en/stable/users/install/shell-completion/) set up, Tab completes `core` and the cloned modules for `switch` and `mr`, the cloned modules for `update-module` and `remove-module`, a checkout's branches for `switch`, and the `--db` values for `phpunit`.

## How it works

1. A `composer.local.json` file lives in the core root (ignored via `.gitignore`).
2. It requires `wikimedia/composer-merge-plugin`, which pulls in everything from core's `composer.json`.
3. The `COMPOSER` env var is set to `composer.local.json` inside the DDEV web container, so Composer reads the overlay instead of core's file.
4. Result: a unified `vendor/` and autoloader with both core's deps and your extras, while core's `composer.json` and `composer.lock` remain untouched.
5. A custom Composer plugin (`drupal-dev/composer-git-installer`) intercepts installs for `drupal-module`, `drupal-theme`, and `drupal-profile` packages. If a git checkout (including a worktree) already exists at the install path, the download is skipped and the package is registered in the installed repository so autoloading works correctly.
6. The same plugin gives the root package and core's path packages (`core/` and `composer/Plugin/*`) the versions from core's `composer.lock`, so `drupal/core` and the `drupal/core-*` plugins install from the checkout on any branch, including issue branches.
7. When `extra.drupal-dev.pin-core-lock` is enabled, the same plugin subscribes to Composer's pre-pool-create event and filters the solver's candidate pool against core's `composer.lock`, so shared packages can only resolve to their locked versions.

Only `composer.local.json` and `composer.local.lock` are written (both ignored via `.gitignore`).

## Advanced

### Changing the module directory layout

By default, modules are installed into `modules/contrib/` (the standard Drupal layout). Both `ddev add-module` and the Composer plugin read the `installer-paths` from your Composer configuration, so you can change the layout by overriding it in `composer.local.json`:

```json
{
    "extra": {
        "installer-paths": {
            "modules/{$name}": ["type:drupal-module"]
        }
    }
}
```

### What happens if you run bare `composer install`

It's harmless. It just overwrites `vendor/` with only core's deps, losing any overlay packages until re-installed. Fix it with:

```bash
ddev composer install
```

## Upgrading

To upgrade, run `ddev add-on get amateescu/ddev-drupal-dev`.

When upgrading the add-on, your `composer.local.json` is preserved (it contains your modules and custom packages). If a new version of the add-on introduces changes to the base `composer.local.json`, check `.ddev/drupal-dev/composer.local.json` for any new dependencies and add them manually.

Earlier versions mirrored core's `config.platform` into `composer.local.json`, which constrained every package in the overlay to core's minimum PHP version. That setting is removed on the next Composer run. Your `composer.local.lock` also recorded it as `platform-overrides`, so run `ddev composer update` once to solve without it.

## Comparison with other add-ons

- **[ddev-drupal-core-dev](https://github.com/justafish/ddev-drupal-core-dev)** -- Core development only. Same project layout (core git checkout), but no contrib module or Composer management. Use this if you only work on core.
- **[ddev-drupal-contrib](https://github.com/ddev/ddev-drupal-contrib)** -- Single contrib module development. Core is pulled in as a Composer dependency. Use this if you work on one contrib module and don't need a core checkout.
- **[ddev-drupal-suite](https://github.com/lussoluca/ddev-drupal-suite)** -- Multiple contrib modules. Similar to ddev-drupal-contrib but supports working on several modules at once. Core is a dependency, not a checkout.

## Credits

**Contributed and maintained by [@amateescu](https://github.com/amateescu)**

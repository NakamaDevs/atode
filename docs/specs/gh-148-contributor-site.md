# GH-148 spec: a contributor site with docs, a changelog, and one footer

Issue: [#148](https://github.com/NakamaDevs/atode/issues/148).
Release: none. No component in `releases.toml` ships the site. A push to
`main` deploys it through `.github/workflows/pages.yml`.

## Goal

A contributor or a self-hoster opens `https://nakamadevs.github.io/atode/`
and finds the correct guide, the state of each app, and the first command to
run. People who only want to use Atode get a link to the user site.

## Scope and non-goals

In scope:

- Four pages: home, docs index, platforms, and changelog.
- One top bar and one footer, written one time in `site/_layout.html`.
- `scripts/site_build.py`, which `scripts/site-build.sh` calls. It uses only
  the Python standard library.
- The paths in `pages.yml` that start a deploy.

Non-goals:

- The user site (Linear NAK-1479). This site only links to it. The links do
  not work before that site is live.
- A copy of the guides. The docs index links to the Markdown files on GitHub.
- New screenshots. `mise run screenshots` made the gallery images of the web
  app on 2026-12-25 with the navigation of #133 and synthetic data.
- The gallery images of the desktop app, the mobile app, and the extension
  popup. They show the old list, so the site does not use them.

## Decisions

- The platforms page used a script to draw its content. It is now plain
  HTML. The page loses the buttons that highlight one platform.
- The build reads the versions, the dates, and the shared packages from the
  repository. A page does not hold a version that a person must update.
- "Fix:" marks an entry only when it is under `### Fixed`. The build does not
  guess the type of an entry that has no subsection.
  "Removed:" and "Security:" work in the same way.
- The changelog has one group for each component of `releases.toml`.
  `atode_local` is not in that file and has no release, so it is not shown.
- NakamaDevs limits GitHub interaction on its public repositories, with no
  end date (owner decision, 2026-12-28). Only people with access to the
  repository can open issues and pull requests, or comment. The home page
  says this above the contribute steps and gives the contact page instead.
- Changes with no release are shown as "Not released yet", with no date.

## Acceptance criteria

`scripts/test_site_build.py` proves AC1 to AC11, AC13, and AC14. A test name contains the
criterion ID.

```gherkin
Scenario: GH148-AC1 Show the same top bar on every page
  Given the site is built
  When I read the top bar of each page
  Then it links to Docs, Self-host, Contribute, Platforms, Changelog, GitHub and "For users" in this order
  And "For users" opens https://nakamadevs.com/projects/atode/
```

```gherkin
Scenario: GH148-AC2 Show the same footer on every page
  Given the site is built
  When I read the footer of each page
  Then it links to GitHub, Changelog, the user site, Privacy, Terms and License (MIT)
  And Privacy and Terms open pages of the user site
```

```gherkin
Scenario: GH148-AC3 Show the new UI on the home page
  Given the gallery has images of the web app with the navigation of #133
  When I read the images of the home page
  Then they are copies of web-signed-in-light.png and web-signed-in-dark.png
  And no page shows a gallery image of the desktop app, the mobile app or the popup
```

```gherkin
Scenario: GH148-AC4 Give each home section one picture or one code block
  Given the home page has a headline and one sentence
  When I read each section of the page
  Then it has one headline and exactly one picture or code block
```

```gherkin
Scenario: GH148-AC5 Keep the code on the home page true
  Given a code block names its source file
  When I compare each line with that file
  Then the file contains the line
```

```gherkin
Scenario: GH148-AC6 Find a guide in the docs index
  Given the docs index has the groups Get started, Develop, Self-host, Architecture, Release and Reference
  When I read the links of each group
  Then each link has a description of one line
  And each link to the repository names a file that exists
```

```gherkin
Scenario: GH148-AC7 Read the releases of each app
  Given releases.toml lists the components
  When I open the changelog page
  Then it has one group for each component, with each release and its date, newest first
  And the page has every version of every CHANGELOG.md of a component
```

```gherkin
Scenario: GH148-AC8 Label a fix
  Given a CHANGELOG.md has an entry under "### Fixed" and an entry under "### Added"
  When the build makes the changelog page
  Then the first entry starts with "Fix:" and the second entry does not
```

```gherkin
Scenario: GH148-AC9 Show changelog text as text
  Given an entry has HTML characters, inline code and an issue number
  When the build makes the changelog page
  Then the HTML characters are escaped
  And the issue number links to the issue, but not inside inline code
```

```gherkin
Scenario: GH148-AC10 Load no script and no file from another host
  Given the site is built
  When I read each page and each stylesheet
  Then no page has a script, a style attribute that loads a file, or an event handler
  And every image, stylesheet, icon and font is a file of the site
```

```gherkin
Scenario: GH148-AC11 Deploy when a source of the site changes
  Given pages.yml lists the paths that start a deploy
  When I compare them with the files that the build reads
  Then every file matches a path
```

```gherkin
Scenario: GH148-AC13 Say who can take part on GitHub
  Given only people with access to the repository can open issues and pull requests, or comment
  When I read the contribute section of the home page
  Then a note above the steps says so, with no end date, and links to https://nakamadevs.com/#contact
  And each step that opens an issue or a pull request, or comments, is for people with access
```

```gherkin
Scenario: GH148-AC14 Name Sessions for each app that has them
  Given the web app, the desktop app and the mobile app have a Sessions view
  When I read the platforms page
  Then the list of each of these apps names sessions
```

```gherkin
Scenario: GH148-AC12 Accept the site before the push
  Given the built site is on a local address
  When the owner reads the four pages at desktop and phone width, in light and dark
  Then the owner accepts the site or names the changes
```

AC12 has no automatic test. The owner does it before the push.

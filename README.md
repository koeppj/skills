# skills

Personal agent skills.

Each skill lives in its own directory with a `SKILL.md`.
Install them into Claude Code with:

```sh
./install.sh    # macOS, Linux
./install.ps1   # Windows
```

With no arguments it shows a menu to choose which skills to install; on a first run all are checked.
Each chosen skill is symlinked into `~/.claude/skills` (on Windows, `install.ps1` falls back to a directory junction when symlinks need admin rights or Developer Mode), and only links that point into this repo are ever removed.

| `install.sh` | `install.ps1` | Effect |
|---|---|---|
| `<skill>...` | `<skill>...` | Add these skills |
| `--remove <skill>...` | `-Remove <skill>...` | Unlink these skills |
| `--all` | `-All` | Install every skill |
| `--list` | `-List` | Show what is installed, changing nothing |

A `requires:` line in a skill's frontmatter names the skills it needs; they are installed with it.
Re-run after renaming or deleting a skill to clear its old link.
A newly added skill starts unchecked, unless nothing is installed yet.
Set `CLAUDE_SKILLS_DIR` to install somewhere else.

| Skill | Purpose |
|---|---|
| `app-store-launch` | Take an iOS or macOS app to its first App Store submission: release pipeline, listing and ASO, website, store media, crash reports, first launch, submit |
| `ask-neon` | Ask Gemini 4 Neon through OpenRouter, capped at USD 0.05 a call |
| `create-image` | Generate or edit an image through OpenRouter, FLUX 3 Klein at about 2 MP by default |
| `focus` | Do only the one task asked, with the smallest change; manual only (`/focus`) |
| `gpt-review` | Independent GPT code review, returned verbatim |
| `herdr` | Work inside Herdr through `hc` and `herdr-app` |
| `manager` | Run a queue of work through Herdr agents: plan, build, self-review and GPT review, fixes, merge; reads the repo's `MANAGER.md`; manual only (`/manager`) |
| `search-console` | Google Search Console: search traffic, URL inspection and sitemaps, for SEO and indexing debugging |
| `rename-space` | Name Herdr spaces "[project] topic" from their agents' recent messages, through Claude Haiku; current space by default |
| `promote-skill` | Move a project-local skill here, stripped of personal and project-specific details |
| `verify-changes` | Verify a change end to end through a Haiku agent, using the repo's own recipe |
| `swift-code-review` | Staff-engineer adversarial review of non-UI Swift business logic |

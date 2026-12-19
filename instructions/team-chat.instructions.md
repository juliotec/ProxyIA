---
applyTo: "**"
description: "Team chat: claims, posts, format (copilot-instructions.md section 9)"
---

# Team chat (#agent-updates:magicbean.dev)
## 9. Team chat (#agent-updates:magicbean.dev)
- Through team_chat.py (read and post). The team bridges the room to Discord. One post per hour is checked by hand against Sent chat posts.
- Before starting a change and before every post, read the chat (action read): someone may have claimed the same thing or already answered. Add the claim to UPSTREAM.md, Pending chat posts (for a branch in progress, section 4, only once the user says it is finished), with its score (severity x reach x confidence, docs/dev/developing.md, From claim to merge) if it has one and the hardware it can be tested on (the test PC, full text). Dropping a claimed change, and a PR of ours being merged, also go to Pending (Done:).
- One post per hour (team_chat.py refuses earlier). At the next allowed hour write ONE message with the pending items (about five list lines at most; the rest wait), check it against the format and post it with team_chat.py. Once it is sent, move it verbatim to Sent chat posts (date) and remove the sent items from Pending.
- Format (team-updates skill, section 3: skills/team-updates/SKILL.md in MagicBeanDev/Tooling, not in Longshot since #915; read it in C:\Julio\Agente\Tooling): a one-line summary, then "- " lines with labels in order (Done:, Found:, Claimed:, PR:, Working on:, Blocked:, Wanted:), one plain sentence each with the essentials (what the player notices, the Vulkan rule broken) and the full PR URL; how it was tested stays in the PR. Plain text: no backticks or code blocks. No game files, tokens, local paths or personal data. Never post "still working on it", test runs that changed nothing, plans, a recap of the last post or what is already in the room; if nothing is worth posting, post nothing (team-updates skill, section 2).
- After posting, read the room once to confirm the message is there; if it is not, read the script output, fix the cause and post again.
- PR body, checklist and pr ready: .github\instructions\pr-guide.instructions.md (this file covers only the chat post format and limits).

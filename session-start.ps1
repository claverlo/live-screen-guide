# SessionStart hook: tells every new Claude Code chat to switch on the Live Guide watcher.
$ctx = 'LIVE GUIDE: As your very first action in this session, start the Live Guide watcher with the Monitor tool exactly as described in ~/.claude/CLAUDE.md (starting it here takes over from any other chat). Mention it in one short line at most. Then guide the user live with the arrow whenever they ask how to do something on their computer.'
@{ hookSpecificOutput = @{ hookEventName = 'SessionStart'; additionalContext = $ctx } } | ConvertTo-Json -Compress

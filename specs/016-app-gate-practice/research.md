# Research 016: App Gate Practice

## R1 How the gate starts: a Shortcuts automation

- **Decision**: setup walks the user through a Shortcuts personal automation per gated app ("When
  <app> is opened → run literacy's Answer Cards action, without asking"). The App Intent checks the
  open window: inside it, it returns at once and the app opens as usual; outside it, it continues in
  the foreground on the gate.
- **Rationale**: the Screen Time shield's action handler can only close or defer; Apple confirms
  there is no supported way to open the parent app from it, and the usual workaround is a
  notification the user must tap (delayed by notification summaries). The automation needs no
  entitlement and no extension.
- **Alternatives**: Family Controls shield plus a notification (two taps, delivery delays, an
  entitlement request); a shield with no hand-off (cannot show cards).
- **Cost**: one automation per app, made by the user; the app picker is Shortcuts'. A deleted
  automation silently un-gates that app.

## R2 Returning to the gated app

- **Decision**: after the cards, the gate opens the gated app by its URL scheme when it has a known
  one, else shows "Continue to <app>" and relies on the system's back control.
- **To verify**: which of the owner's usual apps (Instagram, TikTok, YouTube, Xiaohongshu) expose a
  scheme.

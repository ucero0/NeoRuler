/// connected   - green: session active, ready to measure
/// connecting  - blue, blinking: quick attempts (up to [MeasureService.quickAttempts])
/// unreachable - red: quick attempts failed; retries every 5 s
/// disconnected- grey: disconnected by the user; no retries
enum LinkState { connected, connecting, unreachable, disconnected }

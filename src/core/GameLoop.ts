export type SimulationStep = (deltaSeconds: number) => void;
export type RenderFrame = (alpha: number, frameSeconds: number) => void;

export class GameLoop {
  private readonly fixedStep = 1 / 120;
  private accumulator = 0;
  private previousTime = 0;
  private frameId = 0;
  private running = false;

  constructor(
    private readonly simulate: SimulationStep,
    private readonly render: RenderFrame,
  ) {}

  start(): void {
    if (this.running) return;
    this.running = true;
    this.previousTime = performance.now() / 1000;
    this.frameId = requestAnimationFrame(this.tick);
  }

  stop(): void {
    this.running = false;
    cancelAnimationFrame(this.frameId);
  }

  private readonly tick = (timestampMs: number): void => {
    if (!this.running) return;
    const now = timestampMs / 1000;
    const frameSeconds = Math.min(Math.max(now - this.previousTime, 0), 0.05);
    this.previousTime = now;
    // Never run a huge catch-up burst after Android drops frames.
    // Eight 120 Hz steps are enough to recover without visible physics spikes.
    const maxStepsPerFrame = 8;
    this.accumulator = Math.min(
      this.accumulator + frameSeconds,
      this.fixedStep * maxStepsPerFrame,
    );

    let steps = 0;
    while (this.accumulator >= this.fixedStep && steps < maxStepsPerFrame) {
      this.simulate(this.fixedStep);
      this.accumulator -= this.fixedStep;
      steps += 1;
    }

    this.render(this.accumulator / this.fixedStep, frameSeconds);
    this.frameId = requestAnimationFrame(this.tick);
  };
}

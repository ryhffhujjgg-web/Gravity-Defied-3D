export type ControlName = "throttle" | "brake" | "leanForward" | "leanBack";
export type ControlState = Record<ControlName, boolean>;

const emptyState = (): ControlState => ({
  throttle: false,
  brake: false,
  leanForward: false,
  leanBack: false,
});

export class InputRouter {
  readonly state = emptyState();
  private readonly keyMap: Record<string, ControlName> = {
    ArrowRight: "throttle", KeyD: "throttle",
    ArrowLeft: "brake", KeyA: "brake",
    ArrowUp: "leanBack", KeyW: "leanBack",
    ArrowDown: "leanForward", KeyS: "leanForward",
  };

  constructor(private readonly root: HTMLElement) {
    window.addEventListener("keydown", this.onKeyDown);
    window.addEventListener("keyup", this.onKeyUp);
    window.addEventListener("blur", this.releaseAll);
    document.addEventListener("visibilitychange", this.onVisibilityChange);
    root.querySelectorAll<HTMLButtonElement>("[data-control]").forEach((button) => {
      const control = button.dataset.control as ControlName;
      const press = (event: PointerEvent) => {
        event.preventDefault();
        button.setPointerCapture?.(event.pointerId);
        this.state[control] = true;
        button.classList.add("active");
      };
      const release = (event: PointerEvent) => {
        event.preventDefault();
        this.state[control] = false;
        button.classList.remove("active");
      };
      button.addEventListener("pointerdown", press);
      button.addEventListener("pointerup", release);
      button.addEventListener("pointercancel", release);
      button.addEventListener("lostpointercapture", release);
    });
    root.querySelector<HTMLButtonElement>("#restart")?.addEventListener("click", this.onRestart);
  }

  dispose(): void {
    window.removeEventListener("keydown", this.onKeyDown);
    window.removeEventListener("keyup", this.onKeyUp);
    window.removeEventListener("blur", this.releaseAll);
    document.removeEventListener("visibilitychange", this.onVisibilityChange);
    this.root.querySelector<HTMLButtonElement>("#restart")?.removeEventListener("click", this.onRestart);
    this.releaseAll();
  }

  private readonly onRestart = (): void => {
    this.root.dispatchEvent(new CustomEvent("game-restart"));
  };

  private readonly onKeyDown = (event: KeyboardEvent): void => {
    if (event.code === "KeyR") {
      this.onRestart();
      return;
    }
    const control = this.keyMap[event.code];
    if (control) {
      event.preventDefault();
      this.state[control] = true;
    }
  };

  private readonly onKeyUp = (event: KeyboardEvent): void => {
    const control = this.keyMap[event.code];
    if (control) {
      event.preventDefault();
      this.state[control] = false;
    }
  };

  private readonly onVisibilityChange = (): void => {
    if (document.hidden) this.releaseAll();
  };

  private readonly releaseAll = (): void => {
    Object.assign(this.state, emptyState());
    this.root.querySelectorAll(".active").forEach((element) => element.classList.remove("active"));
  };
}

import { action, type KeyDownEvent, SingletonAction, type WillAppearEvent } from "@elgato/streamdeck";
import { bridge } from "../bridge";
import { smartCallImage } from "../render";

@action({ UUID: "com.calldeck.controls.smart-call" })
export class SmartCallAction extends SingletonAction {
  constructor() {
    super();
    bridge.onChange(() => {
      void this.refresh();
    });
  }

  override async onWillAppear(ev: WillAppearEvent): Promise<void> {
    if (ev.action.isKey()) await this.refresh();
  }

  override async onKeyDown(_ev: KeyDownEvent): Promise<void> {
    bridge.send("smartCall");
  }

  private async refresh(): Promise<void> {
    const rendered = await smartCallImage(bridge.snapshot, bridge.connected);
    for (const action of this.actions) {
      if (!action.isKey()) continue;
      await action.setImage(rendered.image);
      await action.setTitle(rendered.title);
    }
  }
}

import streamDeck from "@elgato/streamdeck";
import { CameraAction } from "./actions/camera";
import { MuteMicAction } from "./actions/mute-mic";
import { SmartCallAction } from "./actions/smart-call";
import { bridge } from "./bridge";

streamDeck.actions.registerAction(new MuteMicAction());
streamDeck.actions.registerAction(new SmartCallAction());
streamDeck.actions.registerAction(new CameraAction());

bridge.start();
streamDeck.connect();

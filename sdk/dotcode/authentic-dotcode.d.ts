export interface DotCodeLogin {
  id: string;
  token: string;
  code: string;
}
export interface DotCodeCell {
  x: number;
  y: number;
  dark: boolean;
}
export interface DotCode {
  cells: DotCodeCell[];
  markers: [number, number][];
  anchors: [number, number][];
  radius: number;
}
export const VERSION: number;
export const RADIUS: number;
export const MARKER_OUTER: number;
export const MARKER_INNER: number;
export const MARKER_DOT: number;
export const RINGS: number;
export const ANCHOR_HALF: number;
export const MARKERS: [number, number][];
export const BULLSEYES: [number, number][];
export const ANCHORS: [number, number][];
export const RING_FIRST: number;
export const RING_STEP: number;
export function parseLoginLink(link: string): DotCodeLogin | null;
export function encode(login: DotCodeLogin): DotCode;
export function layout(): { cells: [number, number][]; count: number; totalBytes: number; ecBytes: number; stride: number };
export function decodeBits(darkByCell: Uint8Array): DotCodeLogin | null;
export function readImage(gray: Uint8Array, width: number, height: number): DotCodeLogin | null;

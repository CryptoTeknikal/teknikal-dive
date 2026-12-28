const size = 320;

class Frames extends AudioWorkletProcessor {
  frame = new Int16Array(size);
  filled = 0;

  process([[channel]]) {
    for (const sample of channel ?? []) {
      this.frame[this.filled++] = Math.max(-1, Math.min(1, sample)) * 32767;
      if (this.filled < size) continue;
      this.port.postMessage(this.frame);
      this.frame = new Int16Array(size);
      this.filled = 0;
    }
    return true;
  }
}

registerProcessor("frames", Frames);

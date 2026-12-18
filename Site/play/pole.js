// Going up a drawn vertical line hand over hand, and sliding down it. A
// port of the app's Swift (LoopCore: PlayPole). Distances are in stage
// points. A ride can begin part of the way up; which way it goes depends
// on how much of the line is above and below.

export class PoleRide {
    constructor(line, side, bottom, top, descending, origin) {
        this.line = line;
        this.side = side;
        this.bottom = bottom;
        this.top = top;
        this.descending = descending;
        this.pause = 0;
        this.origin = origin;
    }
    /// How low and how high the soles can be on this line with the hands
    /// still on it, or null when that is no ride at all.
    static limits(line, world, reach) {
        const h = world.scale;
        const low = Math.max(world.ground.y, line.rect.minY + (0.08 - reach) * h);
        const high = Math.min(world.top - 1.04 * h, line.rect.maxY - reach * h);
        return high - low >= h * 0.34 ? [low, high] : null;
    }
    /// The planted hands are half a stroke apart. Each stays put while the
    /// body passes it, then goes quickly to the next grip.
    hold(offset, height, reach, foot) {
        const pitch = 0.32 * height;
        const at = (foot.y - this.origin) / pitch + offset;
        const step = Math.floor(at);
        const t = Math.min(1, Math.max(0, (at - step - 0.48) / 0.52));
        const climb = this.origin + height * reach + (step - offset + t * t * (3 - 2 * t)) * pitch;
        const slide = foot.y + height * (reach - 0.13 * offset);
        const y = this.descending ? slide : climb;
        const lift = this.descending ? 0 : 0.042 * height * Math.sin(Math.PI * t);
        return { x: this.line.x - this.side * lift, y: Math.max(this.line.rect.minY, Math.min(this.line.rect.maxY, y)) };
    }
}

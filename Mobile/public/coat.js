const paletteGroups = [
  [["yorkie"], [1, -4, -6], [-6, -4, -1], [5, 5, 3], [5, 5, 7]],
  [["sheepdog"], [0, -3, -5], [-5, -5, -1], [2, 4, 6], [5, 6, 8]],
  [["border-collie"], [-2, -2, 0], [-4, -3, -1], [4, 3, 1], [4, 4, 5]],
  [["blue-heeler-mix"], [0, -3, -4], [-4, -3, 0], [4, 4, 2], [4, 4, 5]],
  [["australian-shepherd"], [1, -4, -5], [-6, -5, -1], [3, 4, 3], [6, 6, 7]],
  [["italian-greyhound", "great-dane"], [-5, -3, 2], [-6, -2, 4], [6, 4, -1], [7, 4, 0]],
  [["golden-retriever", "corgi"], [0, -6, -7], [-1, -2, -3], [5, 7, 7], [3, 4, 4]],
  [["mixed", "lab", "dachshund"], [-3, -5, -5], [-2, -2, -1], [7, 5, 3], [2, 3, 3]],
  [["pug", "boxer", "mastiff"], [0, -6, -7], [0, 0, 0], [5, 6, 5], [0, 0, 0]],
];
const fallback = [[], [0, -3, -4], [-3, -2, 0], [4, 4, 4], [3, 3, 3]];

export function coatLook(pet) {
  return pet.chosenDogLook ?? pet.dogGender ?? "classic";
}

export function coatColors(breed, stage, look) {
  const [, boyWarm, boyCool, girlWarm, girlCool] = paletteGroups.find(([names]) => names.includes(breed)) ?? fallback;
  const ageShade = stage < 2 ? (breed === "yorkie" ? [0.46, 0.19][stage] :
    breed === "sheepdog" ? [0.42, 0.19][stage] : 0) : 0;
  const ageColor = look === "boy" ? [boyWarm, boyCool] : look === "girl" ? [girlWarm, girlCool] : null;
  return ageShade || ageColor ? { ageShade, ageColor } : null;
}

function ramp(value, low, high) {
  const x = Math.max(0, Math.min(1, (value - low) / (high - low)));
  return x * x * (3 - 2 * x);
}

// Use the Mac coat palette for the existing painted frames. Keep ink, bright
// markings, tongues, and tennis balls out of the color adjustment.
export function shadeCoat(pixels, { ageShade, ageColor }) {
  for (let offset = 0; offset < pixels.length; offset += 4) {
    if (!pixels[offset + 3]) continue;
    const r = pixels[offset], g = pixels[offset + 1], b = pixels[offset + 2];
    if ((g > r + 2 && g > b + 16) || (r > g + 44 && b > g - 10)) continue;

    if (ageColor) {
      const light = r * .2126 + g * .7152 + b * .0722;
      const middle = ramp(light, 55, 110) * (1 - ramp(light, 216, 247));
      const warmth = ramp(r - b, 10, 53);
      const [warm, cool] = ageColor;
      for (let channel = 0; channel < 3; channel++) {
        pixels[offset + channel] += middle * (warmth * warm[channel] + (1 - warmth) * cool[channel]);
      }
    }
    if (ageShade) {
      const max = Math.max(r, g, b), min = Math.min(r, g, b);
      const amount = ramp(max, 38, 66) * (1 - ramp(max, 178, 222)) *
        (1 - ramp(max - min, 33, 69)) * (1 - ramp(g - r, 4, 15));
      for (let channel = 0; channel < 3; channel++) {
        pixels[offset + channel] *= 1 - ageShade * amount;
      }
    }
  }
}

import 'package:flutter/material.dart';

import '../services/settings.dart';

/// Groups shown as tabs on the style picker.
enum StyleCategory {
  special('Event Specials', Icons.star_rounded),
  cinematic('Cinematic', Icons.movie_filter_outlined),
  future('Future Tech', Icons.memory),
  legends('Legends', Icons.shield_outlined),
  art('Fine Art', Icons.brush_outlined),
  animated('Animated', Icons.animation);

  const StyleCategory(this.label, this.icon);
  final String label;
  final IconData icon;
}

/// One AI transformation the visitor can pick before taking the photo.
class AiStyle {
  const AiStyle({
    required this.id,
    required this.name,
    required this.category,
    required this.icon,
    required this.colors,
    required this.tagline,
    required this.look,
    this.photoreal = false,
  });

  final String id;
  final String name;
  final StyleCategory category;
  final IconData icon;
  final List<Color> colors;

  /// Short line on the style card.
  final String tagline;

  /// What the AI should turn the photo into.
  final String look;

  /// People stay photorealistic with their real faces; only costume, props
  /// and scene change. Otherwise the whole image is redrawn in the style
  /// while keeping everyone recognisable.
  final bool photoreal;
}

const kAiStyles = <AiStyle>[
  // -------------------------------------------------------------- Cinematic
  AiStyle(
    id: 'scifi_blockbuster',
    name: 'Sci-Fi Blockbuster',
    category: StyleCategory.cinematic,
    icon: Icons.movie_filter_outlined,
    colors: [Color(0xFF0B1220), Color(0xFF0EA5E9)],
    tagline: 'Lead role in an epic',
    photoreal: true,
    look:
        'the hero of an epic sci-fi blockbuster film: a sleek futuristic tactical suit, dramatic '
        'teal-and-orange cinematic lighting, a colossal starship and alien skyline behind, '
        'volumetric light rays and subtle anamorphic lens flares, ultra-detailed photorealism',
  ),
  AiStyle(
    id: 'neo_noir',
    name: 'Neo-Noir',
    category: StyleCategory.cinematic,
    icon: Icons.contrast,
    colors: [Color(0xFF0A0A0A), Color(0xFF6B7280)],
    tagline: 'Black & white thriller',
    photoreal: true,
    look:
        'a character in a neo-noir detective film: high-contrast black-and-white photography, a '
        'rain-soaked city street at night, a tailored trench coat, dramatic shadows from window '
        'blinds, fine film grain',
  ),
  AiStyle(
    id: 'space_commander',
    name: 'Space Commander',
    category: StyleCategory.cinematic,
    icon: Icons.rocket_launch_outlined,
    colors: [Color(0xFF1E1B4B), Color(0xFFF59E0B)],
    tagline: 'Mission to a new world',
    photoreal: true,
    look:
        'the commander of a deep-space mission: a detailed modern spacesuit with mission patches '
        '(no real space-agency logos), standing on an alien planet with two moons and a landed '
        'spacecraft behind, cinematic golden rim light',
  ),
  AiStyle(
    id: 'desert_warrior',
    name: 'Desert Warrior',
    category: StyleCategory.cinematic,
    icon: Icons.landscape_outlined,
    colors: [Color(0xFF451A03), Color(0xFFFBBF24)],
    tagline: 'Saga of the dunes',
    photoreal: true,
    look:
        'an epic desert-planet warrior from a sci-fi saga: layered sand-coloured armour and flowing '
        'robes (original design), vast dunes under a giant setting sun, wind-blown sand and '
        'cinematic haze',
  ),

  // ------------------------------------------------------------ Future Tech
  AiStyle(
    id: 'cyborg',
    name: 'Cyborg Upgrade',
    category: StyleCategory.future,
    icon: Icons.memory,
    colors: [Color(0xFF0F172A), Color(0xFF94A3B8)],
    tagline: 'Human 2.0',
    photoreal: true,
    look:
        'a high-end cyborg: realistic polished chrome and carbon-fibre cybernetic plates '
        'seamlessly integrated along the neck, jawline edge and one shoulder, subtle glowing '
        'circuitry, the face itself fully human and unchanged, dark studio with cool rim light',
  ),
  AiStyle(
    id: 'hologram',
    name: 'Hologram',
    category: StyleCategory.future,
    icon: Icons.blur_on,
    colors: [Color(0xFF082F49), Color(0xFF22D3EE)],
    tagline: 'Projected in light',
    look:
        'a glowing blue holographic projection of the person rendered in light: translucent scan '
        'lines, gentle glitch flickers and floating data particles, projected above a futuristic '
        'console in a dark control room',
  ),
  AiStyle(
    id: 'neon_samurai',
    name: 'Neon Samurai',
    category: StyleCategory.future,
    icon: Icons.bolt,
    colors: [Color(0xFF3B0764), Color(0xFFFF2BD6)],
    tagline: 'Cyberpunk warrior',
    photoreal: true,
    look:
        'a cyberpunk samurai: sleek matte-black armour with glowing neon light lines, a high-tech '
        'katana on the back, a rainy neon-lit futuristic alley with holographic signs (no readable '
        'text)',
  ),
  AiStyle(
    id: 'mech_pilot',
    name: 'Mech Pilot',
    category: StyleCategory.future,
    icon: Icons.precision_manufacturing_outlined,
    colors: [Color(0xFF1F2937), Color(0xFFF97316)],
    tagline: 'Ready to launch',
    photoreal: true,
    look:
        'an elite giant-robot pilot in a form-fitting armoured flight suit with glowing panels, '
        'helmet under the arm, standing in a vast hangar in front of a towering battle mech, '
        'industrial spotlights and drifting steam',
  ),
  AiStyle(
    id: 'ai_architect',
    name: 'AI Architect',
    category: StyleCategory.future,
    icon: Icons.hub_outlined,
    colors: [Color(0xFF312E81), Color(0xFF06B6D4)],
    tagline: 'Builder of the future',
    photoreal: true,
    look:
        'a visionary AI architect in a futuristic holographic command centre, surrounded by '
        'floating holographic interfaces, neural-network visualisations and data streams in cyan '
        'and violet light, wearing a sleek minimalist dark outfit',
  ),

  // ---------------------------------------------------------------- Legends
  AiStyle(
    id: 'viking',
    name: 'Viking Warlord',
    category: StyleCategory.legends,
    icon: Icons.shield_outlined,
    colors: [Color(0xFF1C1917), Color(0xFF78716C)],
    tagline: 'Ruler of the north',
    photoreal: true,
    look:
        'a legendary Viking warlord: a fur cloak, engraved leather and chainmail armour, standing '
        'on a cliff above a misty fjord with longships, dramatic overcast light',
  ),
  AiStyle(
    id: 'olympian',
    name: 'Olympian God',
    category: StyleCategory.legends,
    icon: Icons.wb_sunny_outlined,
    colors: [Color(0xFF92400E), Color(0xFFFDE68A)],
    tagline: 'Divine power',
    photoreal: true,
    look:
        'an Olympian god or goddess of Greek myth: flowing white and gold robes, a golden laurel '
        'crown, radiant divine light, standing among marble columns above the clouds at sunset',
  ),
  AiStyle(
    id: 'pharaoh',
    name: 'Pharaoh',
    category: StyleCategory.legends,
    icon: Icons.change_history,
    colors: [Color(0xFF1E3A8A), Color(0xFFEAB308)],
    tagline: 'Gold of the Nile',
    photoreal: true,
    look:
        'an ancient Egyptian pharaoh or queen: ornate gold and lapis-lazuli jewellery, a royal '
        'headdress and fine linen garments, inside a torch-lit temple with carved walls and golden '
        'treasures',
  ),
  AiStyle(
    id: 'shogun',
    name: 'Samurai Shogun',
    category: StyleCategory.legends,
    icon: Icons.local_florist_outlined,
    colors: [Color(0xFF450A0A), Color(0xFFFDA4AF)],
    tagline: 'Honour and steel',
    photoreal: true,
    look:
        'a samurai shogun in ornate traditional lacquered armour with silk cords, cherry-blossom '
        'petals drifting, a feudal Japanese castle at dusk behind',
  ),
  AiStyle(
    id: 'monarch',
    name: 'Royal Monarch',
    category: StyleCategory.legends,
    icon: Icons.workspace_premium_outlined,
    colors: [Color(0xFF4C0519), Color(0xFFEAB308)],
    tagline: 'Your Majesty',
    photoreal: true,
    look:
        'a regal monarch in an ornate velvet, ermine and gold royal robe with a jewelled crown, '
        'in a grand baroque throne room, painterly portrait lighting',
  ),

  // --------------------------------------------------------------- Fine Art
  AiStyle(
    id: 'oil_master',
    name: 'Oil Masterpiece',
    category: StyleCategory.art,
    icon: Icons.brush_outlined,
    colors: [Color(0xFF1C1917), Color(0xFFA16207)],
    tagline: 'Hung in a museum',
    look:
        'a museum-quality classical oil portrait in the manner of the Dutch Golden Age: rich '
        'impasto brush strokes, dramatic chiaroscuro, period attire with a lace collar, an ornate '
        'dark background and aged varnish texture',
  ),
  AiStyle(
    id: 'marble',
    name: 'Marble Statue',
    category: StyleCategory.art,
    icon: Icons.account_balance_outlined,
    colors: [Color(0xFF44403C), Color(0xFFE7E5E4)],
    tagline: 'Carved in stone',
    look:
        'a classical white Carrara marble sculpture of the person: smooth polished stone, carved '
        'hair and drapery, displayed in a grand museum gallery under soft skylight',
  ),
  AiStyle(
    id: 'liquid_gold',
    name: 'Liquid Gold',
    category: StyleCategory.art,
    icon: Icons.diamond_outlined,
    colors: [Color(0xFF422006), Color(0xFFFACC15)],
    tagline: 'Cast in 24 karat',
    look:
        'a luxury sculpture of the person cast in polished liquid gold with mirror-like '
        'reflections, on a black velvet pedestal, dramatic studio lighting on a deep black '
        'background',
  ),
  AiStyle(
    id: 'pop_art',
    name: 'Pop-Art Silkscreen',
    category: StyleCategory.art,
    icon: Icons.palette_outlined,
    colors: [Color(0xFFBE185D), Color(0xFFFACC15)],
    tagline: 'Gallery icon',
    look:
        'a bold pop-art silkscreen portrait: flat vivid colour blocks, visible halftone dots and '
        'slightly offset ink layers, a single striking background colour',
  ),
  AiStyle(
    id: 'ink_wash',
    name: 'Ink Wash',
    category: StyleCategory.art,
    icon: Icons.water_drop_outlined,
    colors: [Color(0xFF111827), Color(0xFFD1D5DB)],
    tagline: 'Brush and rice paper',
    look:
        'an elegant East Asian ink-wash painting: expressive black ink brush strokes, soft grey '
        'washes, a single red seal accent and misty mountains in the background on rice paper',
  ),

  // --------------------------------------------------------------- Animated
  AiStyle(
    id: 'animated_feature',
    name: 'Animated Feature',
    category: StyleCategory.animated,
    icon: Icons.animation,
    colors: [Color(0xFF1D4ED8), Color(0xFFA855F7)],
    tagline: 'Star of the film',
    look:
        'the lead character of a premium 3D animated feature film: refined stylised proportions, '
        'detailed hair and fabric, cinematic lighting with depth of field, a breathtaking '
        'fantasy-tech city in the background',
  ),
  AiStyle(
    id: 'anime_film',
    name: 'Anime Film',
    category: StyleCategory.animated,
    icon: Icons.auto_awesome_outlined,
    colors: [Color(0xFF0369A1), Color(0xFFF472B6)],
    tagline: 'Hand-painted cinema',
    look:
        'a frame from a beautifully hand-painted anime feature film: delicate line art, a '
        'luminous cinematic sky with towering clouds, soft lens glow and an emotional atmosphere',
  ),
  AiStyle(
    id: 'graphic_novel',
    name: 'Graphic Novel',
    category: StyleCategory.animated,
    icon: Icons.menu_book_outlined,
    colors: [Color(0xFF0F172A), Color(0xFFEF4444)],
    tagline: 'Ink and shadow',
    look:
        'a dramatic graphic-novel illustration: bold ink lines, moody cel shading, a limited '
        'cinematic colour palette, rain and city lights',
  ),
];

/// The booth's editing rules plus the chosen style, sent with every request.
/// With [hasReference], a template reference image is sent as image 2 after
/// the guest photo (image 1).
String buildStylePrompt(
  AiStyle style,
  BoothSettings s, {
  bool hasReference = false,
}) {
  final images = hasReference
      ? '''

IMAGES
- Image 1 is the GUEST PHOTO: the only source for who the people are (faces and identity).
- Image 2 is the TEMPLATE REFERENCE: copy its costume/outfit, pose, props, background,
  framing, colours, lighting and art style as faithfully as possible.
- Put the guest(s) from image 1 into the template of image 2. The faces in the result must be
  the guests from image 1, never anyone shown in image 2. Keep the number of people from image 1.
- Ignore any text or logos in image 2 unless they belong to the event branding.'''
      : '';
  final keep = style.photoreal
      ? '''
KEEP EVERY PERSON REAL
- Keep the people photorealistic. Every face must stay exactly as in the photo: same identity,
  face shape, facial features, skin tone, eye colour, expression, hairstyle, hair colour,
  facial hair and glasses. Do not beautify, age, slim or change anyone's face or body type.
- Change ONLY the clothing, accessories and background as described.'''
      : '''
KEEP EVERY PERSON RECOGNISABLE
- Redraw the whole image in the style, but each person must still be instantly recognisable as
  themselves: keep their face shape, facial features, skin tone, hairstyle and hair colour,
  facial hair, glasses and expression, translated faithfully into the style.''';
  return '''
Transform this photo into a premium, cinematic portrait for an AI photo booth at the
"${s.eventName}" technology event.

STYLE: ${style.name}
Turn the people in the photo into ${style.look}.$images
$keep
- Keep the same number of people, in roughly the same pose and positions. Do not add or remove
  anyone.

RULES
- Tasteful and flattering, suitable for a professional public event: nothing gory, sexual,
  violent or offensive.
- Completely original designs: no logos, emblems, costumes or characters from existing movies,
  comics, games or brands.
- No text, letters, numbers or watermarks anywhere in the image${hasReference ? ' (except event branding copied from image 2)' : ''}.
- Vertical portrait composition with the people large and centred, upper body visible.
- Award-winning quality: rich detail, beautiful lighting, polished like a movie poster or
  magazine cover, looks stunning on a big screen.''';
}

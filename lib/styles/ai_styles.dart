import 'package:flutter/material.dart';

import '../services/settings.dart';

/// Groups shown as tabs on the style picker.
enum StyleCategory {
  special('Event Specials', Icons.star_rounded),
  trending('Trending', Icons.trending_up),
  fashion('Fashion', Icons.checkroom_outlined),
  characters('Characters', Icons.person_pin_outlined),
  portraits('Portraits', Icons.portrait_outlined),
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
    this.fullPrompt,
    this.faceRender,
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

  /// Complete prompt for styles that need their own composition (e.g. the
  /// figurine product shot). Replaces the generic portrait instructions;
  /// the booth's safety rules are still appended.
  final String? fullPrompt;

  /// How the face-match pass should render the face (overrides the
  /// photoreal / art-style default).
  final String? faceRender;
}

const kAiStyles = <AiStyle>[
  // --------------------------------------------------------------- Trending
  AiStyle(
    id: 'desk_figurine',
    name: 'Desk Figurine',
    category: StyleCategory.trending,
    icon: Icons.view_in_ar_outlined,
    colors: [Color(0xFF0F172A), Color(0xFF38BDF8)],
    tagline: 'The viral collectible',
    look:
        'a highly detailed 1/7 scale collectible figurine of the person standing on a round clear '
        'acrylic base on a modern computer desk; behind it a premium collector box with the '
        'figure\'s artwork (no words), and a monitor showing the 3D modelling of the figure; soft '
        'natural indoor light, realistic product photography',
    fullPrompt:
        'A high-resolution commercial product photograph of an incredibly detailed 1/7 scale '
        'collectible figure of the person in the photo. The figure has exactly the same face as '
        'the person in the photo: the same face shape, eyes, eyebrows, nose, lips, moustache and '
        'beard, skin tone, hairstyle and hair colour, sculpted with realistic skin. It wears a '
        'stylish smart-casual outfit with intricate clothing textures and stands on a pristine, '
        'transparent circular acrylic base on a modern artist\'s desk surface. Eye-level '
        'close-up, the figure\'s face large and sharp in focus. In the soft-focus background, a '
        'computer monitor displays the complex 3D sculpting model of this same figure, and beside '
        'it stands the figure\'s premium collector box with artwork of the figure. Soft natural '
        'studio light, realistic product photography.',
    faceRender:
        'Render it as a finely sculpted and painted collectible-figure face with realistic skin; '
        'keep the outfit, pose, base, desk, monitor and box exactly the same.',
  ),
  AiStyle(
    id: 'retro_bollywood',
    name: 'Retro Bollywood',
    category: StyleCategory.trending,
    icon: Icons.local_movies_outlined,
    colors: [Color(0xFF7F1D1D), Color(0xFFF59E0B)],
    tagline: '90s film-star portrait',
    photoreal: true,
    look:
        'a 1990s retro Bollywood film-star portrait: women in a flowing chiffon saree with the '
        'pallu blowing in the wind, men in a classic double-breasted suit or embroidered kurta, '
        'warm golden-hour light, soft grainy film texture, dreamy vintage colours and a romantic '
        'old-cinema backdrop',
  ),
  AiStyle(
    id: 'y2k_flash',
    name: 'Y2K Flash',
    category: StyleCategory.trending,
    icon: Icons.flash_on_outlined,
    colors: [Color(0xFF581C87), Color(0xFFF0ABFC)],
    tagline: 'Digicam party vibe',
    photoreal: true,
    look:
        'an early-2000s digital camera party photo: harsh direct on-camera flash, slightly '
        'overexposed look, Y2K fashion with a glossy satin or metallic jacket over a high-neck '
        'top, tinted sunglasses on the head and chunky silver accessories, a night-out backdrop '
        'with soft bokeh lights',
  ),
  AiStyle(
    id: 'film_35mm',
    name: '35mm Film',
    category: StyleCategory.trending,
    icon: Icons.camera_roll_outlined,
    colors: [Color(0xFF3F2A14), Color(0xFFD6A35C)],
    tagline: 'Analog aesthetic',
    photoreal: true,
    look:
        'an analog 35mm film portrait: warm Kodak-style colour grading, natural film grain, soft '
        'halation around highlights, candid relaxed expression, casual stylish outfit, a sunlit '
        'city street at golden hour',
  ),
  AiStyle(
    id: 'pro_headshot',
    name: 'Pro Headshot',
    category: StyleCategory.trending,
    icon: Icons.badge_outlined,
    colors: [Color(0xFF1E293B), Color(0xFF64748B)],
    tagline: 'Profile-picture ready',
    photoreal: true,
    look:
        'a polished professional corporate headshot: a well-tailored modern blazer, confident '
        'friendly expression, soft three-point studio lighting, a clean softly blurred modern office '
        'background, crisp high-end retouching that still looks natural',
  ),
  AiStyle(
    id: 'action_figure_box',
    name: 'Action Figure Box',
    category: StyleCategory.trending,
    icon: Icons.inventory_2_outlined,
    colors: [Color(0xFF0C4A6E), Color(0xFFF97316)],
    tagline: 'Collector\'s edition',
    look:
        'a premium collector\'s-edition action figure of the person sealed in a clear blister pack '
        'on a stylish card backing, with mini tech accessories (laptop, headphones, coffee cup, '
        'drone) in their own slots; glossy toy plastic, studio product lighting; the packaging has '
        'no words or logos',
  ),

  // ---------------------------------------------------------------- Fashion
  AiStyle(
    id: 'runway',
    name: 'Runway Couture',
    category: StyleCategory.fashion,
    icon: Icons.checkroom_outlined,
    colors: [Color(0xFF111111), Color(0xFFE5E5E5)],
    tagline: 'Fashion-week moment',
    photoreal: true,
    look:
        'a high-fashion model walking a luxury fashion-week runway: an avant-garde couture outfit '
        'with sculptural tailoring, dramatic runway spotlights, photographers\' flashes and a '
        'blurred audience on both sides',
  ),
  AiStyle(
    id: 'magazine_cover',
    name: 'Magazine Cover',
    category: StyleCategory.fashion,
    icon: Icons.auto_stories_outlined,
    colors: [Color(0xFF9F1239), Color(0xFFFDA4AF)],
    tagline: 'Cover-star shoot',
    photoreal: true,
    look:
        'the cover star of a glossy high-fashion magazine photoshoot (without any text): striking '
        'designer outfit, bold editorial pose, flawless beauty lighting with a clean seamless '
        'colour backdrop',
  ),
  AiStyle(
    id: 'old_money',
    name: 'Old Money',
    category: StyleCategory.fashion,
    icon: Icons.sailing_outlined,
    colors: [Color(0xFF14532D), Color(0xFFD9C8A9)],
    tagline: 'Quiet luxury',
    photoreal: true,
    look:
        'old-money quiet-luxury style: refined cream and navy tailoring, a cashmere knit over the '
        'shoulders, elegant minimal accessories, on the terrace of a Mediterranean yacht club with '
        'a sailboat harbour behind, soft sunny light',
  ),
  AiStyle(
    id: 'streetwear',
    name: 'Streetwear Editorial',
    category: StyleCategory.fashion,
    icon: Icons.style_outlined,
    colors: [Color(0xFF1F2937), Color(0xFFA3E635)],
    tagline: 'Hype drop',
    photoreal: true,
    look:
        'a streetwear fashion editorial: an oversized designer jacket, cargo pants and statement '
        'sneakers (no brand logos), a confident pose in a gritty urban underpass with neon accents '
        'and a low-angle wide shot',
  ),
  AiStyle(
    id: 'red_carpet',
    name: 'Red Carpet Glam',
    category: StyleCategory.fashion,
    icon: Icons.stars_outlined,
    colors: [Color(0xFF7F1D1D), Color(0xFFFACC15)],
    tagline: 'Premiere night',
    photoreal: true,
    look:
        'a VIP guest at a glamorous movie premiere night, shown from the chest up: an elegant '
        'long-sleeved designer evening outfit or a sharp velvet tuxedo, classy and modest, '
        'photographers\' camera flashes, a red carpet with golden stanchions and a warm golden '
        'premiere backdrop (no readable text)',
  ),

  AiStyle(
    id: 'kpop_pastel',
    name: 'K-Pop Pastel Studio',
    category: StyleCategory.fashion,
    icon: Icons.favorite_border,
    colors: [Color(0xFF6D28D9), Color(0xFFFBCFE8)],
    tagline: 'Idol photo card',
    photoreal: true,
    look:
        'a K-pop idol studio portrait: soft lavender knit cardigan layered over crisp white '
        'collared shirt, clean smooth pastel blush-pink studio backdrop, bright diffused ring-light '
        'illumination with crisp eye catchlights, playful modern portrait aesthetic',
  ),
  AiStyle(
    id: 'festive_glam',
    name: 'Festive Fairy-Light Glam',
    category: StyleCategory.fashion,
    icon: Icons.celebration_outlined,
    colors: [Color(0xFF713F12), Color(0xFFFDE68A)],
    tagline: 'Celebration ready',
    photoreal: true,
    look:
        'a festive glam portrait: shimmering champagne-gold embroidered festive evening attire with '
        'delicate gold earrings, softly blurred golden fairy-light curtain and red-carpet bokeh '
        'background, flattering warm flash fill light, balanced headroom',
  ),

  // ------------------------------------------------------------- Characters
  AiStyle(
    id: 'superhero',
    name: 'Superhero',
    category: StyleCategory.characters,
    icon: Icons.flight_takeoff,
    colors: [Color(0xFF1E3A8A), Color(0xFFDC2626)],
    tagline: 'Your own hero',
    photoreal: true,
    look:
        'an original superhero in a sleek high-tech suit with a unique emblem of their own (not '
        'any existing hero), a flowing cape, standing heroically on a skyscraper rooftop above a '
        'city at dusk, cinematic movie-poster lighting',
  ),
  AiStyle(
    id: 'sorcerer',
    name: 'Sorcerer',
    category: StyleCategory.characters,
    icon: Icons.auto_fix_high_outlined,
    colors: [Color(0xFF2E1065), Color(0xFF22D3EE)],
    tagline: 'Master of the arcane',
    photoreal: true,
    look:
        'a powerful sorcerer in an ornate dark robe with glowing runes, conjuring swirling magical '
        'energy between the hands, inside an ancient candle-lit library with floating books',
  ),
  AiStyle(
    id: 'elf_ranger',
    name: 'Elf Ranger',
    category: StyleCategory.characters,
    icon: Icons.forest_outlined,
    colors: [Color(0xFF14532D), Color(0xFF86EFAC)],
    tagline: 'Guardian of the woods',
    photoreal: true,
    look:
        'an elegant elf ranger with subtly pointed ears, a hooded green cloak and finely crafted '
        'leather armour, a longbow over the shoulder, in an enchanted misty forest with sun rays',
  ),
  AiStyle(
    id: 'vampire_noble',
    name: 'Vampire Noble',
    category: StyleCategory.characters,
    icon: Icons.nights_stay_outlined,
    colors: [Color(0xFF1A0505), Color(0xFFB91C1C)],
    tagline: 'Gothic elegance',
    photoreal: true,
    look:
        'an aristocratic vampire noble (elegant, not scary): a rich Victorian velvet coat with a '
        'high collar, pale moonlit glow, a gothic castle hall with candelabras and stained glass',
  ),
  AiStyle(
    id: 'bounty_hunter',
    name: 'Space Bounty Hunter',
    category: StyleCategory.characters,
    icon: Icons.gps_fixed,
    colors: [Color(0xFF292524), Color(0xFFEA580C)],
    tagline: 'Outlaw of the galaxy',
    photoreal: true,
    look:
        'a rugged space bounty hunter in weathered original armour and a long dust coat, helmet '
        'held at the side so the face is fully visible, on a dusty frontier spaceport with ships '
        'landing in the haze',
  ),

  // -------------------------------------------------------------- Portraits
  AiStyle(
    id: 'corner_office',
    name: 'Corner Office Executive',
    category: StyleCategory.portraits,
    icon: Icons.business_center_outlined,
    colors: [Color(0xFF0F2744), Color(0xFF7DD3FC)],
    tagline: 'Leadership portrait',
    photoreal: true,
    look:
        'a corner-office executive portrait: tailored dark navy blazer over crisp open-collar white '
        'shirt, modern sunlit glass high-rise office overlooking softly blurred city skyline, clean '
        'natural front window light, sharp corporate editorial detail',
  ),
  AiStyle(
    id: 'executive_lounge',
    name: 'Executive Lounge Founder',
    category: StyleCategory.portraits,
    icon: Icons.weekend_outlined,
    colors: [Color(0xFF3B2412), Color(0xFFD4A373)],
    tagline: 'Founder energy',
    photoreal: true,
    look:
        'a startup founder portrait: smart-casual camel wool blazer over fine black knit crew-neck, '
        'luxury minimalist walnut-wood and leather lounge with warm amber pendant lights in soft '
        'bokeh, refined studio key light, authentic skin texture',
  ),
  AiStyle(
    id: 'keynote_stage',
    name: 'Keynote Stage Leader',
    category: StyleCategory.portraits,
    icon: Icons.mic_external_on_outlined,
    colors: [Color(0xFF1C1917), Color(0xFFD4AF37)],
    tagline: 'Own the stage',
    photoreal: true,
    look:
        'a keynote speaker portrait: sleek charcoal tailored suit and white shirt on a modern dark '
        'conference keynote stage, softly blurred warm gold and slate geometric stage lights '
        'behind, crisp front lighting with subtle golden shoulder rim light',
  ),
  AiStyle(
    id: 'classic_monochrome',
    name: 'Classic Monochrome Studio',
    category: StyleCategory.portraits,
    icon: Icons.filter_b_and_w_outlined,
    colors: [Color(0xFF0A0A0A), Color(0xFFA3A3A3)],
    tagline: 'Timeless black & white',
    photoreal: true,
    look:
        'a timeless black-and-white fine-art studio portrait: tailored dark wool suit and white '
        'shirt, textured dark charcoal mottled canvas backdrop, soft directional Rembrandt '
        'lighting, subtle monochrome film grain',
  ),
  AiStyle(
    id: 'golden_balcony',
    name: 'Golden-Hour Balcony',
    category: StyleCategory.portraits,
    icon: Icons.wb_twilight_outlined,
    colors: [Color(0xFF7C2D12), Color(0xFFFBCFE8)],
    tagline: 'Sunset glow',
    photoreal: true,
    look:
        'a golden-hour lifestyle portrait: chic cream linen blazer over pastel sage top, sunlit '
        'garden rooftop balcony framed with pink bougainvillea blossoms and warm sunset bokeh, '
        'glowing golden-hour lighting, soft 35mm analog film warmth',
  ),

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
    id: 'anime_sunset',
    name: 'Dreamy Anime Sunset',
    category: StyleCategory.animated,
    icon: Icons.filter_drama_outlined,
    colors: [Color(0xFFBE185D), Color(0xFFFED7AA)],
    tagline: 'Pastel daydream',
    look:
        'an original hand-painted anime-inspired digital illustration: cozy pastel peach sweater, '
        'drifting pink blossom petals against glowing golden-pink sunset clouds, luminous soft '
        'shading, keeping the person\'s recognizable face shape, eyes, smile and hairstyle',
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
  if (style.fullPrompt != null) {
    return '''
${style.fullPrompt}$images
- Keep the same number of people as in the photo; do not add or remove anyone.
- Tasteful and flattering, suitable for a professional public event.
- Completely original designs: no logos, emblems or characters from existing movies, comics,
  games or brands. No readable text, letters or watermarks${hasReference ? ' (except event branding copied from image 2)' : ''}.''';
  }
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

/// Second pass: image 1 = the styled result, image 2 = close-up of the
/// guest's real face. Redraws only the face so it matches the real person.
String buildFaceMatchPrompt(AiStyle style) {
  final render = style.faceRender != null
      ? style.faceRender!
      : style.photoreal
      ? 'Keep it photorealistic with natural skin texture.'
      : 'Render the face in exactly the same art style as the rest of image 1 '
            '(same brushwork, line work, shading and colours), not as a photo.';
  return '''
Image 1 is a styled portrait ("${style.name}") created for a photo booth. Image 2 is a close-up
photo of the real person.

Edit image 1 so the face is unmistakably the person from image 2: exactly the same face shape,
jawline, eyes, eyebrows, nose, lips, smile, facial hair, skin tone and complexion, age, hairline,
hairstyle and glasses (if any). Do not lighten or darken the skin. Do not beautify, slim or age
the face.

Keep everything else in image 1 exactly the same: outfit, accessories, pose, head angle, lighting,
colours, background, framing and composition. $render
Seamless and natural, as if the person really posed for it. No text.''';
}

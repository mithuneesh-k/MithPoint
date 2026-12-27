import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';

import '../../../core/database/app_database.dart';

enum MithShelfId {
  book,
  video,
  article,
  podcast,
  movie,
  show,
  music,
}

class MithShelfDef {
  const MithShelfDef({
    required this.id,
    required this.aisleNumber,
    required this.label,
    required this.shortLabel,
    required this.subtitle,
    required this.mediumLabel,
    required this.accentColor,
    required this.woodTop,
    required this.woodBottom,
    required this.icon,
    required this.namePrefix,
    required this.colPrefix,
    required this.emptyHint,
  });

  final MithShelfId id;
  final String aisleNumber;
  final String label;
  final String shortLabel;
  final String subtitle;
  final String mediumLabel;
  final Color accentColor;
  final Color woodTop;
  final Color woodBottom;
  final IconData icon;
  final String namePrefix;
  final String colPrefix;
  final String emptyHint;
}

class MithShelfRowBucket {
  const MithShelfRowBucket({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.isToRead,
    required this.isRead,
    required this.collection,
    required this.items,
  });

  final String id;
  final String title;
  final String subtitle;
  final bool isToRead;
  final bool isRead;
  final LibraryCollection? collection;
  final List<LibraryItem> items;
}

class LibraryShelvesSpec {
  /// Exact canonical Shelf order requested by the user:
  /// Books -> Videos -> Articles -> Podcasts -> Movies -> TV Shows -> Music
  static const List<MithShelfDef> shelves = [
    MithShelfDef(
      id: MithShelfId.book,
      aisleNumber: '01',
      label: 'Book Shelf',
      shortLabel: 'Books',
      subtitle: 'To Read → Books Read · Drag & Drop Between Rows',
      mediumLabel: 'Hardcover Planks',
      accentColor: Color(0xFFB45309),
      woodTop: Color(0xFF92400E),
      woodBottom: Color(0xFF451A03),
      icon: LucideIcons.book_open,
      namePrefix: 'Books:',
      colPrefix: 'lcol_book_',
      emptyHint: 'Add books with cover art & Archive.org PDF links.',
    ),
    MithShelfDef(
      id: MithShelfId.video,
      aisleNumber: '02',
      label: 'Video Shelf',
      shortLabel: 'Videos',
      subtitle: 'YouTube, Instagram, Facebook & MithPoint Tapes',
      mediumLabel: 'Cinema Tapes',
      accentColor: Color(0xFFDC2626),
      woodTop: Color(0xFF991B1B),
      woodBottom: Color(0xFF450A0A),
      icon: LucideIcons.circle_play,
      namePrefix: 'Videos:',
      colPrefix: 'lcol_vid_',
      emptyHint: 'Share YouTube, Instagram, or Facebook links into MithPoint.',
    ),
    MithShelfDef(
      id: MithShelfId.article,
      aisleNumber: '03',
      label: 'Article Press',
      shortLabel: 'Articles',
      subtitle: 'Newspaper Broadsheets, Essays & Clippings',
      mediumLabel: 'Newspaper Rack',
      accentColor: Color(0xFF2563EB),
      woodTop: Color(0xFF334155),
      woodBottom: Color(0xFF0F172A),
      icon: LucideIcons.newspaper,
      namePrefix: 'Articles:',
      colPrefix: 'lcol_art_',
      emptyHint: 'Save essays and web articles into your Newspaper rack.',
    ),
    MithShelfDef(
      id: MithShelfId.podcast,
      aisleNumber: '04',
      label: 'Podcast Studio',
      shortLabel: 'Podcasts',
      subtitle: 'Shows, Broadcast Decks & Audio Takeaways',
      mediumLabel: 'Studio Decks',
      accentColor: Color(0xFF9333EA),
      woodTop: Color(0xFF581C87),
      woodBottom: Color(0xFF2E1065),
      icon: LucideIcons.headphones,
      namePrefix: 'Podcasts:',
      colPrefix: 'lcol_pod_',
      emptyHint: 'Add podcasts with show notes & episode takeaways.',
    ),
    MithShelfDef(
      id: MithShelfId.movie,
      aisleNumber: '05',
      label: 'Movie CD Collection',
      shortLabel: 'Movies',
      subtitle: 'Movie Lists as Glossy CD Disc Binders & Posters',
      mediumLabel: 'CD Disc Cases',
      accentColor: Color(0xFF0284C7),
      woodTop: Color(0xFF0369A1),
      woodBottom: Color(0xFF082F49),
      icon: LucideIcons.disc_3,
      namePrefix: 'Movies:',
      colPrefix: 'lcol_mov_',
      emptyHint: 'Your Letterboxd films & curated lists appear here.',
    ),
    MithShelfDef(
      id: MithShelfId.show,
      aisleNumber: '06',
      label: 'TV Channel Guide',
      shortLabel: 'TV Shows',
      subtitle: 'Tune Channels, Flip Series & Track Seasons',
      mediumLabel: 'TV Channels',
      accentColor: Color(0xFF7C3AED),
      woodTop: Color(0xFF4C1D95),
      woodBottom: Color(0xFF1E1B4B),
      icon: LucideIcons.tv,
      namePrefix: 'Shows:',
      colPrefix: 'lcol_show_',
      emptyHint: 'Add TV series to tune them directly on your MithOS TV set.',
    ),
    MithShelfDef(
      id: MithShelfId.music,
      aisleNumber: '07',
      label: 'Music Vinyl Crates',
      shortLabel: 'Music',
      subtitle: '19 Spotify Playlists as Grooved Vinyl Record Crates',
      mediumLabel: 'Vinyl LPs',
      accentColor: Color(0xFF059669),
      woodTop: Color(0xFF065F46),
      woodBottom: Color(0xFF022C22),
      icon: LucideIcons.disc,
      namePrefix: 'Playlist:',
      colPrefix: 'lcol_mus_',
      emptyHint: 'Your Spotify vinyl crates and tracks live here.',
    ),
  ];

  static const List<String> _letterboxdRowOrder = [
    'lcol_mov_my_favourites',
    'lcol_mov_indian',
    'lcol_mov_mcu_ranked',
    'lcol_mov_marvel_non_mcu',
    'lcol_mov_dc_movies_ranked',
    'lcol_mov_xmen_ranked',
    'lcol_mov_harry_potter_ranked',
    'lcol_mov_jurassic_ranked',
    'lcol_mov_comedy',
    'lcol_mov_romcoms',
    'lcol_mov_liked_films',
    'lcol_mov_watchlist',
  ];

  static const List<String> _spotifyRowOrder = [
    'lcol_mus_isai_malai',
    'lcol_mus_feelio_desi',
    'lcol_mus_ajright_ajright_ajright',
    'lcol_mus_me_thun_s_desi',
    'lcol_mus_hope_oosi',
    'lcol_mus_absolute_swiftnema',
    'lcol_mus_amboria',
    'lcol_mus_the_other_side',
    'lcol_mus_la_la_land',
    'lcol_mus_scores',
    'lcol_mus_me_thun_s',
    'lcol_mus_feelio',
    'lcol_mus_adrenalinos',
    'lcol_mus_michael',
    'lcol_mus_the_greatest_showman',
    'lcol_mus_tick_tick_boom',
    'lcol_mus_walter_mitty',
    'lcol_mus_classy',
    'lcol_mus_filmania',
  ];

  static const Map<String, List<String>> _canonicalItemOrder = {
    'lcol_books_read': [
      'Atomic Habits',
      'The Psychology of Money',
      'Ikigai',
      'Deep Work',
      'Mindset',
      'Turning Points',
      'How to Be an Efficient Student',
      'Oxford Dictionary',
    ],
    'lcol_mov_my_favourites': [
      'The Secret Life of Walter Mitty',
      'Superman',
      'Spider-Man: No Way Home',
      'Bruce Almighty',
      'The Greatest Showman',
      'Serendipity',
      'Back to the Future',
      'Tropic Thunder',
      'Iron Man',
      'La La Land',
      'How to Train Your Dragon',
      'Guardians of the Galaxy',
      'The Curious Case of Benjamin Button',
      'Mufasa: The Lion King',
      'Harry Potter and the Prisoner of Azkaban',
      'The Nice Guys',
      'Free Guy',
    ],
    'lcol_mov_indian': [
      'RRR',
      'Lucky Baskhar',
      'Jai Bhim',
      'Oopiri',
      'Maaveeran',
      'Nanban',
      'Enthiran',
      'HIT: The 2nd Case',
      'Ayan',
      'Soorarai Pottru',
      'M. Kumaran S/O Mahalakshmi',
      'Doctor',
      'Dragon',
      'Maan Karate',
      'Kalki 2898-AD',
      'Comali',
      'Jailer 2',
      'Muthu',
      'Hanu-Man',
      'Kalakalappu',
    ],
    'lcol_mov_mcu_ranked': [
      'Spider-Man: No Way Home',
      'Iron Man',
      'Guardians of the Galaxy',
      'Deadpool & Wolverine',
      'Avengers: Endgame',
      'The Avengers',
      'Avengers: Infinity War',
      'Avengers: Age of Ultron',
      'Captain America: Civil War',
      'Thor: Ragnarok',
      'Spider-Man: Brand New Day',
      'Thunderbolts*',
      'Guardians of the Galaxy Vol. 2',
      'The Fantastic 4: First Steps',
      'Doctor Strange',
      'Doctor Strange in the Multiverse of Madness',
      'Spider-Man: Far From Home',
      'Spider-Man: Homecoming',
      'Guardians of the Galaxy Vol. 3',
      'Shang-Chi and the Legend of the Ten Rings',
      'Black Panther',
      'Captain America: The Winter Soldier',
      'Iron Man 2',
      'Ant-Man',
      'Captain America: The First Avenger',
      'Black Panther: Wakanda Forever',
      'Captain America: Brave New World',
      'Eternals',
      'Iron Man 3',
      'Thor',
      'Ant-Man and the Wasp',
      'The Incredible Hulk',
      'Ant-Man and the Wasp: Quantumania',
      'Thor: Love and Thunder',
      'The Marvels',
      'Captain Marvel',
      'Black Widow',
      'Thor: The Dark World',
    ],
    'lcol_mov_marvel_non_mcu': [
      'Spider-Man: Across the Spider-Verse',
      'The Amazing Spider-Man 2',
      'Spider-Man 2',
      'Spider-Man: Into the Spider-Verse',
      'Spider-Man',
      'Spider-Man 3',
      'The Amazing Spider-Man',
      'Ghost Rider',
      'Venom',
      'Hulk',
      'Daredevil',
      'Fantastic Four',
      'Fantastic Four: Rise of the Silver Surfer',
      'Ghost Rider: Spirit of Vengeance',
      'Venom: Let There Be Carnage',
      'Venom: The Last Dance',
      'Madame Web',
      'Kraven the Hunter',
      'Morbius',
    ],
    'lcol_mov_dc_movies_ranked': [
      'Superman',
      'The Batman',
      'The Dark Knight',
      'Batman Begins',
      'The Dark Knight Rises',
      'The Suicide Squad',
      'The Flash',
      'Batman v Superman: Dawn of Justice',
      "Zack Snyder's Justice League",
      'Man of Steel',
      'Supergirl',
      'Shazam!',
      'Joker',
      'Blue Beetle',
      'Wonder Woman',
      'Black Adam',
      'Justice League',
      'Green Lantern',
      'Suicide Squad',
      'Aquaman',
      'Wonder Woman 1984',
      'Shazam! Fury of the Gods',
      'Aquaman and the Lost Kingdom',
    ],
    'lcol_mov_xmen_ranked': [
      'Deadpool & Wolverine',
      'Logan',
      'X-Men: First Class',
      'Deadpool',
      'Deadpool 2',
      'X-Men Origins: Wolverine',
      'X-Men: Days of Future Past',
      'X-Men: Apocalypse',
      'X-Men',
      'Dark Phoenix',
      'X2',
      'The Wolverine',
      'X-Men: The Last Stand',
      'The New Mutants',
    ],
    'lcol_mov_harry_potter_ranked': [
      'Harry Potter and the Prisoner of Azkaban',
      'Harry Potter and the Goblet of Fire',
      "Harry Potter and the Philosopher's Stone",
      'Harry Potter and the Deathly Hallows: Part 2',
      'Harry Potter and the Half-Blood Prince',
      'Harry Potter and the Chamber of Secrets',
      'Harry Potter and the Order of the Phoenix',
      'Harry Potter and the Deathly Hallows: Part 1',
    ],
    'lcol_mov_jurassic_ranked': [
      'Jurassic World',
      'Jurassic World Dominion',
      'Jurassic World Rebirth',
      'Jurassic Park',
      'Jurassic World: Fallen Kingdom',
      'The Lost World: Jurassic Park',
      'Jurassic Park III',
    ],
    'lcol_mov_comedy': [
      'Tropic Thunder',
      '21 Jump Street',
      'The Hangover',
      'This Is the End',
      'Grown Ups',
      'Mean Girls',
      "We're the Millers",
      'Due Date',
      'Harold & Kumar Go to White Castle',
      '22 Jump Street',
      'The Hangover Part III',
      'American Wedding',
      'Grown Ups 2',
      'American Reunion',
      'Ted',
      'Ted 2',
      'Superhero Movie',
      'Ace Ventura: When Nature Calls',
      'Dumb and Dumber',
      'Zoolander',
      'The Internship',
      'The Interview',
      'Scott Pilgrim vs. the World',
      'The Hangover Part II',
      'Knocked Up',
      'American Pie',
      'The 40 Year Old Virgin',
      'American Pie 2',
      'Harold & Kumar Escape from Guantanamo Bay',
      'Superbad',
      'Role Models',
      'White Chicks',
      'Old School',
      'Harold & Kumar Go to Amsterdam',
    ],
    'lcol_mov_romcoms': [
      'Serendipity',
      'Voicemails for Isabelle',
      'Fools Rush In',
      '27 Dresses',
      'Love Actually',
      '50 First Dates',
      '17 Again',
      "She's Out of My League",
      'The Proposal',
      'Blended',
      'Just Go with It',
      'Crazy, Stupid, Love.',
      'How to Lose a Guy in 10 Days',
      'Palm Springs',
      'Notting Hill',
      '10 Things I Hate About You',
      'Just Like Heaven',
      'Legally Blonde',
      '13 Going on 30',
    ],
    'lcol_mov_liked_films': [
      'Superman',
      'Oppenheimer',
      'Spider-Man: Across the Spider-Verse',
      'The Batman',
      'La La Land',
      'Interstellar',
      'The Truman Show',
      'Se7en',
      'Forrest Gump',
      'Dead Poets Society',
      'The Secret Life of Walter Mitty',
      'Frankenstein',
      'Mufasa: The Lion King',
      'Zootopia 2',
      'Bruce Almighty',
      'Abhiyum Naanum',
      'Project Hail Mary',
      'RRR',
      'Jai Bhim',
      'Oopiri',
      'Ayan',
      'HIT: The 2nd Case',
      'Lucky Baskhar',
      'Minnal Murali',
      'Avengers: Infinity War',
      'Spider-Man: No Way Home',
      'Aanandam',
      'Michael',
      'The Proposal',
      'Karuppu',
      'The Sheep Detectives',
      'The Greatest Showman',
      'Spider-Man: Brand New Day',
      'Jailer 2',
      'The Internship',
      'Thunderbolts*',
      'Guardians of the Galaxy Vol. 3',
      'Fools Rush In',
      'Avengers: Doomsday',
    ],
    'lcol_mov_watchlist': [
      'Limitless',
      'Horrible Bosses',
      'Catch Me If You Can',
      'Pineapple Express',
      'Gifted',
      'How to Make a Killing',
      'Die Hard',
      'Clayface',
      'Eternity',
      'Dorothy',
    ],
    'lcol_mus_isai_malai': [
      'Nallaru Po - From "Dude"',
      'Kannukulla',
      'Aasa Kooda - From "Think Indie"',
      'Singari',
      'Sithira Puthiri - From "Think Indie"',
      'Oorum Blood - From "Dude"',
      'Pavazha Malli - From "Think Indie"',
      'Radhimaa - From "Think Indie"',
      'Salambala (From "Madharaasi") (Tamil)',
      'Vizhi Veekura - From "Think Indie"',
      'The metro proposal',
      'Magale - From "Baththa"',
      'Katchi Sera - From "Think Indie"',
      'Mannana vandhana – Sad version',
    ],
    'lcol_mus_feelio_desi': [
      'Mundhinam',
      'Maanja',
      'Kan Irandil',
      'Nee Kobapattal',
      'Un Vizhigalil',
      'Un Paarvaiyil',
      'Yaar Indha Saalai Oram',
      'Vannarapettayila (From "Maaveeran")',
      'Veesum Velichathile',
      'Konjam -1',
      'Tharam Maara Single',
      'Venmathiye',
      'Hi Sonna Pothum (From "Comali")',
      'Ayyo Ayyo',
      'Pooparikka Neeyum',
      'Thangamey',
      'Kadhaippoma',
      'Aathi',
      'Yaaradu',
      'Vizhi Moodi',
      'Adiyae Kolluthey',
      'Velicha Poove',
      'Aagaayam',
      'Mun Andhi',
      'Valayapatti',
      'Step It Up',
      'Ennavale Adi Ennavale',
      'Nenjukkul Peidhidum',
      'Vaaya moodi summa iru da',
      'Sirikkadhey (From "Remo")',
      'Lolita',
      'Pakkam Vanthu',
      'Senjitaley (From "Remo")',
      'Venmegam',
      'Selfie Pulla',
      'Chellamma (From "Doctor")',
      'Meesa Beauty (From "Remo")',
      'Tamilselvi (From "Remo")',
      'Nagarum',
      'Nangaai',
      'Engeyo Paartha',
      'Pookkalae Sattru Oyivedungal',
      'America Yendralum',
      'Adada Adada',
      'Chinna Chinna Kangal',
      'Olli Belli Jelli Belli',
      'Konjam Konjam',
      'Pattambuchi',
      'Minnalai Pidithu',
      'Oodhaa Kalaru',
      'Arabu Naadu',
      'Ammi Mithichachi',
      'Paakaadhae Paakaadhae',
      'Idicha Pacharasi',
      'Kozhi Veda Kozhi',
      'Asku Laska',
    ],
    'lcol_mus_ajright_ajright_ajright': [
      "World's Smallest Violin",
      "Yes I'm A Mess",
      'Way Less Sad',
      'Inertia',
      'The Plane That Never Lands',
      'Bang!',
      '100 Bad Days',
      "3 O'Clock Things",
      'The Good Part',
      "The Entertainment's Here",
      'Maybe Man',
      'Burn The House Down - Live from the Hollywood Bowl',
      'Christmas in June',
      'Karma',
      '2085',
      'Weak',
      'Sober Up (feat. Rivers Cuomo)',
      'The Big Goodbye',
      'Bummerland',
      'The Dumb Song',
      'The DJ is Crying for Help',
      "Don't Throw Out My Legos",
      'God is Really Real',
    ],
    'lcol_mus_me_thun_s_desi': [
      'Kutti Story (From "Master")',
      'Ullaallaa - From "Petta"',
      'Lucky Baskhar Title Track (Tamil)',
      'Pala Pala',
      'Boomi Enna Suthudhe',
      'Rise Of Dragon - From "Dragon"',
      'Jolly O Gymkhana (From "Beast")',
      'Edhirthu Nill',
      'Aadungada Enna Suthi (From "Pokkiri")',
      'What a Karavaad (From "Velai Illa Pattadhaari")',
      'Yethi Yethi',
      'Aagasam',
      'Naattu Koothu (From "Rrr")',
      'Oliyum Oliyum',
      'Nan Adicha',
      'Kokkorakko (From "Gilli")',
      'Natpu (From "Rrr")',
      'Marana Mass - From "Petta"',
      'Eedaa Eedaa',
      'Pudhidhaa',
      'Naan Romba',
      'Chennai City Gangsta',
      'Danga Maari Oodhari',
      'Mersal Arasan',
      'Jithu Jilladi',
      'Aalaporaan Thamizhan (From "Mersal")',
      'Arabic Kuthu - Halamithi Habibo (From "Beast")',
      'Verithanam (From "Bigil")',
      'Illuminati - From "Aavesham"',
      'Whistle Podu',
      'Pathala Pathala (From "Vikram")',
      'Thee Minnal',
      'Varuthapadatha Vaalibar Sangam',
      'Aaluma Doluma',
      'Kudukku',
    ],
    'lcol_mus_hope_oosi': [
      'Vidhi Maarudha (From "Lucky Baskhar")(Tamil)',
      'Thala Kodhum (From "Jai Bhim")',
      'Pouraadalaam',
      'Iraivaa',
      'Unmai Orunaal Vellum',
      'Vandhaai Ayya',
      'Nenjame (From "Doctor")',
      'Shoot the Kuruvi',
      'Voda Voda Voda',
      'Mazhai Thulli (From "Sangamam")',
      'Komuram Beemano',
      'Idhuvum Kadandhu Pogum (The Healing Song) (From "Netrikann")',
      'Mun Sellada',
      'Vinaa Vinaa',
      'Voda Voda Dhooram Korayala',
      'Kanneer Sindha',
      'Poi Varavaa',
    ],
    'lcol_mus_absolute_swiftnema': [
      'Opalite',
      'Shake It Off',
      "Blank Space (Taylor's Version)",
      'Love Story',
      "Style (Taylor's Version)",
      "22 (Taylor's Version)",
      "Enchanted (Taylor's Version)",
      'I Knew It, I Knew You - From "Toy Story 5"',
      'The Fate of Ophelia',
      'Cruel Summer',
      'Look What You Made Me Do',
      'Welcome To New York',
      'You Belong With Me (Taylor’s Version)',
      "Mr. Perfectly Fine (Taylor's Version) (From The Vault)",
      'Lover',
      "Message In A Bottle (Taylor's Version) (From The Vault)",
      'Anti-Hero',
      'august',
      'Ruin The Friendship',
      'Karma',
      'Daylight',
      "Wildest Dreams (Taylor's Version)",
      'Paper Rings',
      '...Ready For It?',
      'Don’t Blame Me',
      'Fifteen',
      'Getaway Car',
      'All Too Well',
      'I Know Places',
      'The Way I Loved You',
      'cardigan',
      'Wonderland',
      'Bad Blood',
      'Actually Romantic',
      'New Romantics',
      'Elizabeth Taylor',
      "I Knew You Were Trouble (Taylor's Version)",
      'Delicate',
      "Out Of The Woods (Taylor's Version)",
      'Bejeweled',
      'London Boy',
      "All Too Well (Taylor's Version)",
    ],
    'lcol_mus_amboria': [
      'Our Way',
      'Good To Be',
      'Curls In the Wind',
      "Don't You Worry",
      'Sky is the Limit',
      'Belong Together',
      'I Hope It All Works Out',
      'Who Knows',
      'Closer To Me',
      'Hate That I Still Love You',
      'Hair Toss, Arms Crossed',
      'The Long Way',
      'Academy Street',
      'My Love!',
      'Bruises and Stains',
      'Waves',
      'Second Best',
      "Someone That's Better",
      'Company',
      'Good To Be - Acoustic',
      'Hello World',
      'It’s Us Again',
      'Rockwood',
      'Fever',
      'Under the Willow',
    ],
    'lcol_mus_the_other_side': [
      'Opalite',
      'Blank Space',
      'Style',
      'Love Story',
      'Shake It Off',
      'The Fate of Ophelia',
      'You Belong With Me',
      'Cruel Summer',
      "Enchanted (Taylor's Version)",
      'I Knew It, I Knew You - From "Toy Story 5"',
      "22 (Taylor's Version)",
      'Anti-Hero',
      'Karma',
      'Ruin The Friendship',
      'Lover',
      'Houdini',
      'Levitating',
      'Illusion',
      'Manchild',
      'Training Season',
      'Espresso',
      'Please Please Please',
      'Taste',
      'Goodbye',
      'Waka Waka (This Time for Africa) [The Official 2010 FIFA World Cup (TM) Song] (feat. Freshlyground)',
      'Call Me',
      'Lover Girl',
      'From The Start',
      'I Thought I Saw Your Face Today',
      'drop dead',
      'Whenever, Wherever',
      'APT.',
      'Señorita',
      'Pretty Little Baby',
      'Numb Little Bug',
      'Man I Need',
      'So Easy (To Fall In Love)',
      'Make Your Own Kind Of Music',
      'Unstoppable',
      'deja vu',
      'the cure',
      'Oops!...I Did It Again',
      'Be My Baby',
      'Never Enough',
      'Someone In The Crowd',
      'Love Me Not',
      '...Baby One More Time',
      'vampire',
      'Skyfall',
      'BIRDS OF A FEATHER',
      'Toxic',
      'Young And Beautiful',
      'A Thousand Miles',
      'Call Me Maybe',
      'On The Floor',
      'Pocketful of Sunshine',
      'That’s So True',
      'august',
      'Umbrella',
      'Make Your Own Kind Of Music - Single Version',
      'The End Of The World - From “Avengers: Doomsday”',
    ],
    'lcol_mus_la_la_land': [
      'City Of Stars - From "La La Land" Soundtrack',
      'A Lovely Night',
      'Planetarium',
      'Another Day Of Sun',
      'Someone In The Crowd',
      'Summer Montage / Madeline',
      'Epilogue',
      'Mia & Sebastian’s Theme',
      "Herman's Habit",
      'Start A Fire',
      'Engagement Party',
      'Audition (The Fools Who Dream)',
      'The End',
    ],
    'lcol_mus_scores': [
      'Eyjafjallajökull',
      'The Fantastic Four: First Steps Main Theme - From "The Fantastic Four: First Steps"',
      'Theme from Superman (Official Trailer Version)',
      'Look Up',
      'The Avengers',
      'Portals',
      'A Watchful Guardian',
      'Loki Green Theme',
      'Can You Hear The Music',
      'TVA - From "Loki"/Score',
      'Superman Theme - Epic Version',
      'Test Driving Toothless (from How to Train Your Dragon)',
      'Spider-Man: Homecoming Suite - from "Spider-Man: Homecoming" Soundtrack',
      'Flight',
      'Across the Spider-Verse (Start a Band)',
      'Spider-Woman (Gwen Stacy)',
      'Spider-Man 2 Main Title',
      'The Batman - from "The Batman"',
      'Interstellar Main Theme (From "Interstellar")',
      'Mission: Impossible Theme',
      'Spider-Man India (Pavitr Prabhakar)',
      'Deadpool & Wolverine - Like A Prayer - MOVIE VERSION',
      'Cornfield Chase',
      'What Are You Going to Do When You Are Not Saving the World?',
      'Anakin vs. Obi-Wan',
      'Test Drive (How To Train Your Dragon) - Epic Version',
      'Planetarium',
      'Time',
      'Why Do We Fall?',
      'Misty Mountains',
      'Last Son',
      'Mumbattan Madness',
      'A Romantic Flight',
    ],
    'lcol_mus_me_thun_s': [
      "World's Smallest Violin",
      'Punkrocker (feat. Iggy Pop) - As featured in Superman',
      "I'm Just Ken",
      'Mr. Blue Sky',
      'Bye Bye Bye',
      'Come and Get Your Love - Single Version',
      'I\'ll Be There for You - Theme From "Friends"',
      '5 Years Time',
      'September',
      'Our Way',
      'Billie Jean',
      'Hooked On A Feeling',
      "Yes I'm A Mess",
      'The Greatest Show',
      "We Didn't Start the Fire",
      'Escape (The Pina Colada Song)',
      'Flower In A Hurricane (feat. Tame Impala, SZA, King Gizzard & the Lizard Wizard) [From GTAVI: Original Score]',
      'Starman - 2012 Remaster',
      'Do Ya Wanna Taste It',
      'Good To Be',
      'I Want It That Way',
      '30/90',
      'Everybody Wants To Rule The World',
      'Oh Lord',
      'Never Gonna Give You Up',
      'I Always Wanted A Brother',
      'Like a Prayer - Choir Version From “Deadpool & Wolverine”',
      'The Mighty Crabjoys Theme (feat. Lou Lou Safran & Foxy Shazam)',
      'Way Less Sad',
      'I Ran',
      "I Ain't Worried",
      'Burn The House Down - Live from the Hollywood Bowl',
      'Bang!',
      'Gold - 2003 Remaster',
      '24K Magic',
      'Rasputin - Single Version',
      'Uptown Funk (feat. Bruno Mars)',
      '100 Bad Days',
      'The Lazy Song',
      'Never Ending Story',
      "I'm Gonna Be (500 Miles)",
      'Space Oddity - 2015 Remaster',
      'Bennie And The Jets - Remastered 2014',
      'Uptown Girl',
      'Man in the Mirror',
      "3 O'Clock Things",
      'Another Day Of Sun',
      'From Now On',
      "Everybody (Backstreet's Back) - Radio Edit",
      'Dear Mr. Fantasy - Remastered 2010',
      'Maybe Man',
      'Come Alive',
      'Stayin Alive',
      'The Other Side',
      'Sunshine',
      'Boho Days',
      'All Star',
      "I'm Still Standing",
      'Safe and Sound',
    ],
    'lcol_mus_feelio': [
      'City Of Stars - From "La La Land" Soundtrack',
      'Rewrite The Stars',
      'made for me',
      'What Makes You Beautiful',
      'Every Breath You Take',
      'Escape (The Pina Colada Song)',
      'Fairytale',
      'Until I Found You (with Em Beihold) - Em Beihold Version',
      'Die With A Smile',
      'her',
      'Sky is the Limit',
      'A Lovely Night',
      'Earrings',
      'Iris',
      'Perfect',
      "There's Nothing Holdin' Me Back",
      'Babydoll',
      'I Just Might',
      'Uptown Girl',
      'Love Grows (Where My Rosemary Goes)',
      'I Think They Call This Love - Cover',
      'Made In Japan',
      'Story of My Life',
      'Hey Blondie',
      'Cha Cha Cha',
      'Sweet Caroline',
      'Last Christmas',
      "Can't Take My Eyes off You",
      'Steal My Girl',
      'Drag Me Down',
      'Hotel California - 2013 Remaster',
      'You & I',
      'Put Your Head On My Shoulder',
      'The Way You Make Me Feel',
      'Therapy',
      'Accidentally In Love - From "Shrek 2" Soundtrack',
      'Señorita',
      'back to friends',
      'Cheri Cheri Lady',
      'Arcade (feat. FLETCHER)',
    ],
    'lcol_mus_adrenalinos': [
      'Believer',
      'Edhirthu Nill',
      'Oru Pere Varalaaru (From "Jana Nayagan")',
      'Pathikichu (From "Vidaamuyarchi")',
      'Ella Pugazhum',
      'Petta Paraak - From "Petta"',
      'Hukum - Thalaivar Alappara - Tamil (From "Jailer")',
      'Thani Vazhi',
      'Arjunar Villu (From "Gilli")',
      'The One',
      'Toofan',
      'Vandhaai Ayya',
      'Dheera Dheera',
      'Verappa - Extended - From "Karuppu"',
    ],
    'lcol_mus_michael': [
      'Man in the Mirror - 2012 Remaster',
      'Billie Jean',
      'Bad - 2012 Remaster',
      'Beat It',
      'Thriller',
      "Don't Stop 'Til You Get Enough",
      'Chicago',
      'Human Nature',
      'Remember the Time',
      'Rock with You - Single Version',
      'Black or White',
      'Smooth Criminal - 2012 Remaster',
      'You Are Not Alone',
      'Off the Wall',
      'Baby Be Mine',
      'Stranger in Moscow',
      "They Don't Care About Us",
    ],
    'lcol_mus_the_greatest_showman': [
      'The Greatest Show',
      'Come Alive',
      'From Now On',
      'Rewrite The Stars',
      'A Million Dreams',
      'The Other Side',
      'Never Enough',
      'This Is Me',
      'Tightrope',
    ],
    'lcol_mus_tick_tick_boom': [
      '30/90',
      'Boho Days',
      'Green Green Dress',
      'No More',
      "Johnny Can't Decide",
      'Sunday',
      'Play Game',
      'Therapy',
      'Swimming',
      'Come to Your Senses',
      'Real Life',
      'Why',
      'Louder Than Words',
      'Come to Your Senses - end credit version',
      'Green Green Dress - bonus track',
      'Out Of My Dreams - bonus track',
      'Only Takes a Few - bonus track',
    ],
    'lcol_mus_walter_mitty': [
      'Eyjafjallajökull',
      'Into The Harbor',
      'Time & Life',
      'Walter Sees Cheryl',
      'Arctic Fantasy',
      'Walter Time',
      'Building Rescue',
      'Afghan Trek',
      'Paperclip',
      'Dangling Piano',
      'Wallet',
      'Clue #1',
      'Clue #2',
      'Ted vs Walter',
      'Sixth Avenue',
      'Button',
      'The Beckoning',
      'Pub Decision',
      'Shark Attack',
      'Eruption',
      'Cup Reminders',
      'Skateboard Delivery',
      'Conan Cab',
      'You Finish His Work',
      'Quintessence',
      "I'm Right Here",
      'Stationary Cycle',
    ],
    'lcol_mus_classy': [
      'As It Was',
      'A Million Dreams',
      'Night Changes',
      '7 Years',
      'End of Beginning',
      'The Nights',
      'Arcade',
      "There's Nothing Holdin' Me Back",
      'Heat Waves',
      'Cradles',
      'The Lazy Song',
      'Payphone',
      'Stereo Hearts (feat. Adam Levine)',
      'Skyfall',
      'Viva La Vida',
      'See You Again',
      'Faded',
      'Safe and Sound',
      'Sorry',
      'Oops!...I Did It Again',
      'Come Alive',
      'Never Enough',
      'Mockingbird',
      'City Of Stars',
      'Sign of the Times',
      'Rain Drops Keep Falling on My Head',
      'A Man Without Love',
    ],
    'lcol_mus_filmania': [
      'From Now On',
      'The Greatest Show',
      'Speechless (Full)',
      'Into the Unknown',
      'A Million Dreams',
      'Defying Gravity',
      'This Is Me',
      'Where You Are',
      'A Whole New World',
      "You'll Be Back",
      'Show Yourself',
      'Alexander Hamilton',
      'Let It Go - From "Frozen"/Soundtrack Version',
      'Surface Pressure',
      'For Good - Live from the Gershwin Theatre',
      "How Far I'll Go",
      'That Would Be Enough',
      'Some Things Never Change - From "Frozen 2"/Soundtrack Version',
      'My Shot',
      'Part of Your World',
      'The Other Side',
      'Aaron Burr, Sir',
      'For the First Time in Forever (Reprise) - From "Frozen"/Soundtrack Version',
      'The Schuyler Sisters',
      'Come Alive',
      'Friend Like Me',
      'Dear Theodosia',
      'Reflection',
      'You Will Be Found',
      'For Good',
      'Prince Ali',
      'Arabian Nights (2019)',
      'Candy Store',
      "It's Quiet Uptown",
      'Honor To Us All',
      'Anybody Have a Map?',
      'No One Mourns the Wicked',
      'Love in Paradise',
      'Wait for It',
      'Do You Want to Build a Snowman? - From "Frozen"/Soundtrack Version',
    ],
  };

  static MithShelfId shelfForMediaType(String mediaType) {
    final mt = mediaType.trim().toLowerCase();
    return switch (mt) {
      'movie' || 'film' => MithShelfId.movie,
      'show' || 'series' || 'tv' => MithShelfId.show,
      'video' || 'youtube' => MithShelfId.video,
      'music' || 'album' || 'track' => MithShelfId.music,
      'article' || 'website' || 'document' => MithShelfId.article,
      'podcast' || 'audio' => MithShelfId.podcast,
      _ => MithShelfId.book,
    };
  }

  static String mediaTypeForShelf(MithShelfId shelf) {
    return switch (shelf) {
      MithShelfId.book => 'book',
      MithShelfId.video => 'video',
      MithShelfId.article => 'article',
      MithShelfId.podcast => 'podcast',
      MithShelfId.movie => 'movie',
      MithShelfId.show => 'show',
      MithShelfId.music => 'music',
    };
  }

  static MithShelfDef defFor(MithShelfId id) =>
      shelves.firstWhere((s) => s.id == id);

  /// Repairs common UTF-8 read-as-Latin-1 mojibake emojis and strips shelf prefixes.
  static String cleanCollectionLabel(String raw, [String? stripPrefix]) {
    var text = raw.trim();
    if (RegExp(r'[\u00C3\u00C2\u00F0]').hasMatch(text)) {
      try {
        final bytes = text.codeUnits.map((c) => c & 0xFF).toList();
        text = utf8.decode(bytes, allowMalformed: false);
      } catch (_) {}
    }
    if (stripPrefix != null && stripPrefix.isNotEmpty) {
      final escaped = RegExp.escape(stripPrefix);
      text = text.replaceFirst(RegExp('^$escaped\\s*', caseSensitive: false), '');
    }
    return text.trim().isEmpty ? raw : text.trim();
  }

  static bool collectionBelongsToShelf(
    LibraryCollection col,
    MithShelfId shelfId,
    Map<String, MithShelfId> itemShelfById,
    Map<String, List<String>> linksByCollection,
  ) {
    final id = col.id.toLowerCase();
    final name = col.name.toLowerCase();
    switch (shelfId) {
      case MithShelfId.movie:
        if (id.startsWith('lcol_mov_') ||
            id.startsWith('lcol_lb_') ||
            name.startsWith('movies:') ||
            name.contains('letterboxd')) {
          return true;
        }
        break;
      case MithShelfId.book:
        if (id.startsWith('lcol_book') ||
            id == 'lcol_books_read' ||
            name.startsWith('books:') ||
            name == 'books read' ||
            name.contains('to read')) {
          return true;
        }
        break;
      case MithShelfId.music:
        if (id.startsWith('lcol_mus_') || name.startsWith('playlist:')) {
          return true;
        }
        break;
      case MithShelfId.show:
        if (id.startsWith('lcol_show_') || name.startsWith('shows:')) {
          return true;
        }
        break;
      case MithShelfId.video:
        if (id.startsWith('lcol_vid_') || name.startsWith('videos:')) {
          return true;
        }
        break;
      case MithShelfId.article:
        if (id.startsWith('lcol_art_') || name.startsWith('articles:')) {
          return true;
        }
        break;
      case MithShelfId.podcast:
        if (id.startsWith('lcol_pod_') || name.startsWith('podcasts:')) {
          return true;
        }
        break;
    }

    final linked = linksByCollection[col.id] ?? const [];
    if (linked.isNotEmpty) {
      return linked.any((rid) => itemShelfById[rid] == shelfId);
    }
    return false;
  }

  static bool _isToRead(LibraryCollection col) {
    final n = col.name.toLowerCase();
    return col.id.contains('to_read') ||
        n.contains('to read') ||
        n.contains('want to read');
  }

  static List<LibraryItem> _sortItemsForRow(
    String colId,
    List<LibraryItem> items,
  ) {
    final canon = _canonicalItemOrder[colId];
    if (canon == null) {
      // Preserve creation/database order — NEVER alphabetical!
      return [...items]..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    }
    final rankMap = <String, int>{};
    for (var i = 0; i < canon.length; i++) {
      rankMap.putIfAbsent(canon[i].toLowerCase(), () => i);
    }
    return [...items]..sort((a, b) {
        final ra = rankMap[a.title.trim().toLowerCase()];
        final rb = rankMap[b.title.trim().toLowerCase()];
        if (ra != null && rb != null) return ra.compareTo(rb);
        if (ra != null) return -1;
        if (rb != null) return 1;
        return a.createdAt.compareTo(b.createdAt);
      });
  }

  static List<MithShelfRowBucket> buildShelfRows({
    required MithShelfId shelfId,
    required List<LibraryItem> allItems,
    required List<LibraryCollection> allCollections,
    required List<LibraryCollectionItem> allLinks,
  }) {
    final def = defFor(shelfId);
    final itemById = {for (final i in allItems) i.id: i};
    final itemShelfById = {
      for (final i in allItems) i.id: shelfForMediaType(i.mediaType)
    };
    final linksByCol = <String, List<String>>{};
    for (final l in allLinks) {
      linksByCol.putIfAbsent(l.collectionId, () => []).add(l.resourceId);
    }

    final shelfCols = allCollections
        .where((c) =>
            collectionBelongsToShelf(c, shelfId, itemShelfById, linksByCol))
        .toList();

    final canonRowOrder = shelfId == MithShelfId.movie
        ? _letterboxdRowOrder
        : shelfId == MithShelfId.music
            ? _spotifyRowOrder
            : const <String>[];
    final canonColRank = <String, int>{
      for (var i = 0; i < canonRowOrder.length; i++) canonRowOrder[i]: i,
    };

    shelfCols.sort((a, b) {
      if (shelfId == MithShelfId.book) {
        final aRank = _isToRead(a)
            ? 0
            : a.id == 'lcol_books_read'
                ? 1
                : 2;
        final bRank = _isToRead(b)
            ? 0
            : b.id == 'lcol_books_read'
                ? 1
                : 2;
        if (aRank != bRank) return aRank.compareTo(bRank);
      }
      final ca = canonColRank[a.id];
      final cb = canonColRank[b.id];
      if (ca != null && cb != null) return ca.compareTo(cb);
      if (ca != null) return -1;
      if (cb != null) return 1;
      return a.createdAt.compareTo(b.createdAt);
    });

    final rows = <MithShelfRowBucket>[];
    final assignedIds = <String>{};

    for (final col in shelfCols) {
      final rawLinked = (linksByCol[col.id] ?? const [])
          .map((rid) => itemById[rid])
          .whereType<LibraryItem>()
          .where((it) => shelfForMediaType(it.mediaType) == shelfId)
          .toList();

      final dedup = <String, LibraryItem>{};
      for (final it in rawLinked) {
        dedup.putIfAbsent(it.id, () => it);
      }
      final sorted = _sortItemsForRow(col.id, dedup.values.toList());
      for (final it in sorted) {
        assignedIds.add(it.id);
      }
      rows.add(
        MithShelfRowBucket(
          id: col.id,
          title: cleanCollectionLabel(col.name, def.namePrefix),
          subtitle: col.description,
          isToRead: _isToRead(col),
          isRead: col.id == 'lcol_books_read' ||
              col.name.toLowerCase() == 'books read',
          collection: col,
          items: sorted,
        ),
      );
    }

    final shelfItems = allItems
        .where((i) => shelfForMediaType(i.mediaType) == shelfId)
        .toList();
    final unassigned = shelfItems
        .where((i) => !assignedIds.contains(i.id))
        .toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));

    if (shelfId == MithShelfId.book) {
      final hasToRead = rows.any((r) => r.isToRead);
      final hasRead = rows.any((r) => r.isRead);
      if (!hasToRead) {
        final planned = unassigned.where((i) => i.status == 'planned').toList();
        for (final p in planned) {
          assignedIds.add(p.id);
        }
        rows.insert(
          0,
          MithShelfRowBucket(
            id: '__virtual_to_read__',
            title: 'To Read',
            subtitle: 'Next on your wooden reading shelf',
            isToRead: true,
            isRead: false,
            collection: null,
            items: planned,
          ),
        );
      }
      if (!hasRead) {
        final done = unassigned.where((i) => i.status == 'completed').toList();
        for (final d in done) {
          assignedIds.add(d.id);
        }
        rows.add(
          MithShelfRowBucket(
            id: '__virtual_read__',
            title: 'Books Read',
            subtitle: 'Completed & shelved hardcovers',
            isToRead: false,
            isRead: true,
            collection: null,
            items: done,
          ),
        );
      }
      final leftover = shelfItems.where((i) => !assignedIds.contains(i.id)).toList();
      if (leftover.isNotEmpty) {
        rows.add(
          MithShelfRowBucket(
            id: '__unassigned__',
            title: 'Currently Reading & Desk Stack',
            subtitle: 'Active books not placed in a row yet',
            isToRead: false,
            isRead: false,
            collection: null,
            items: leftover,
          ),
        );
      }
    } else if (unassigned.isNotEmpty || rows.isEmpty) {
      rows.add(
        MithShelfRowBucket(
          id: '__unassigned_${shelfId.name}__',
          title: rows.isEmpty ? def.mediumLabel : 'Loose Items on Shelf',
          subtitle: 'Unshelved ${def.shortLabel.toLowerCase()}',
          isToRead: false,
          isRead: false,
          collection: null,
          items: unassigned,
        ),
      );
    }

    return rows;
  }
}

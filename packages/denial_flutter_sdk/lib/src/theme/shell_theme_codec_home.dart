part of 'shell_theme_codec.dart';

ShellHomeTokens _homeTokens(ShellThemeFields f, ShellHomeTokens d) =>
    ShellHomeTokens(
      label: f.object('label', d.label, _textStyle),
      labelShadowBlur: f.field('labelShadowBlur', d.labelShadowBlur, As.length),
      drawer: f.object('drawer', d.drawer, _drawerTokens),
      folder: f.object('folder', d.folder, _folderTokens),
      holdMenu: f.object('holdMenu', d.holdMenu, _holdMenuTokens),
      editor: f.object('editor', d.editor, _homeEditorTokens),
    );

ShellDrawerTokens _drawerTokens(ShellThemeFields f, ShellDrawerTokens d) =>
    ShellDrawerTokens(
      fieldHeight: f.field('fieldHeight', d.fieldHeight, As.length),
      glyph: f.field('glyph', d.glyph, As.length),
      pillArea: f.field('pillArea', d.pillArea, As.length),
      narrowWidth: f.field('narrowWidth', d.narrowWidth, As.length),
      fieldText: f.object('fieldText', d.fieldText, _textStyle),
      placeholderWeight: f.field(
        'placeholderWeight',
        d.placeholderWeight,
        As.weight,
      ),
      emptyText: f.object('emptyText', d.emptyText, _textStyle),
      recentText: f.object('recentText', d.recentText, _textStyle),
      icon: f.field('icon', d.icon, const Optional(As.length)),
      tileMaxWidth: f.field(
        'tileMaxWidth',
        d.tileMaxWidth,
        const Optional(As.tileWidth),
      ),
      minColumns: f.field('minColumns', d.minColumns, As.count),
      columnGap: f.field('columnGap', d.columnGap, As.length),
      label: f.optionalObject('label', d.label, _textStyle),
    );

ShellFolderTokens _folderTokens(ShellThemeFields f, ShellFolderTokens d) =>
    ShellFolderTokens(
      margin: f.field('margin', d.margin, As.length),
      padding: f.field('padding', d.padding, As.length),
      gap: f.field('gap', d.gap, As.length),
      maxTileWidth: f.field('maxTileWidth', d.maxTileWidth, As.length),
      tileHeight: f.field('tileHeight', d.tileHeight, As.length),
      titleHeight: f.field('titleHeight', d.titleHeight, As.length),
      radius: f.field('radius', d.radius, As.length),
      scrim: f.field('scrim', d.scrim, As.color),
      tint: f.field('tint', d.tint, As.color),
      open: f.field('open', d.open, As.duration),
      close: f.field('close', d.close, As.duration),
      title: f.object('title', d.title, _textStyle),
      fill: f.field('fill', d.fill, const Choice(ShellFolderFill.values)),
      edge: f.field('edge', d.edge, As.flag),
      label: f.optionalObject('label', d.label, _textStyle),
    );

ShellHoldMenuTokens _holdMenuTokens(
  ShellThemeFields f,
  ShellHoldMenuTokens d,
) => ShellHoldMenuTokens(
  width: f.field('width', d.width, As.length),
  row: f.field('row', d.row, As.length),
  divider: f.field('divider', d.divider, As.length),
  padding: f.field('padding', d.padding, As.length),
  iconGap: f.field('iconGap', d.iconGap, As.length),
  margin: f.field('margin', d.margin, As.length),
  radius: f.field('radius', d.radius, As.length),
  dim: f.field('dim', d.dim, As.color),
  open: f.field('open', d.open, As.duration),
  handOff: f.field('handOff', d.handOff, As.duration),
  fold: f.field('fold', d.fold, As.duration),
  shadow: f.object('shadow', d.shadow, _shadow),
  rowInset: f.field('rowInset', d.rowInset, As.length),
  rowIcon: f.field('rowIcon', d.rowIcon, As.length),
  glyph: f.field('glyph', d.glyph, As.length),
  rowRadius: f.field('rowRadius', d.rowRadius, As.length),
  press: f.field('press', d.press, As.share),
  pressDuration: f.field('pressDuration', d.pressDuration, As.duration),
  rowText: f.object('rowText', d.rowText, _textStyle),
);

ShellHomeEditorTokens _homeEditorTokens(
  ShellThemeFields f,
  ShellHomeEditorTokens d,
) => ShellHomeEditorTokens(
  dim: f.field('dim', d.dim, As.share),
  top: f.field('top', d.top, As.length),
  bottom: f.field('bottom', d.bottom, As.length),
  cardsInset: f.field('cardsInset', d.cardsInset, As.length),
  cardGap: f.field('cardGap', d.cardGap, As.length),
  cardRadius: f.field('cardRadius', d.cardRadius, As.length),
  cardPadding: f.field('cardPadding', d.cardPadding, As.length),
  cardFill: f.field('cardFill', d.cardFill, As.share),
  cardBorder: f.field('cardBorder', d.cardBorder, As.share),
  cardBorderWidth: f.field('cardBorderWidth', d.cardBorderWidth, As.length),
  currentBorderWidth: f.field(
    'currentBorderWidth',
    d.currentBorderWidth,
    As.length,
  ),
  addGlyph: f.field('addGlyph', d.addGlyph, As.length),
  addGap: f.field('addGap', d.addGap, As.length),
  removeSize: f.field('removeSize', d.removeSize, As.length),
  removeGlyph: f.field('removeGlyph', d.removeGlyph, As.length),
  islandGap: f.field('islandGap', d.islandGap, As.length),
  islandMaxWidth: f.field('islandMaxWidth', d.islandMaxWidth, As.length),
  islandMargin: f.field('islandMargin', d.islandMargin, As.length),
  islandRadius: f.field('islandRadius', d.islandRadius, As.length),
  islandPadding: f.object('islandPadding', d.islandPadding, _insets),
  rowPadding: f.field('rowPadding', d.rowPadding, As.length),
  rowPlate: f.field('rowPlate', d.rowPlate, As.length),
  rowGlyph: f.field('rowGlyph', d.rowGlyph, As.length),
  rowGap: f.field('rowGap', d.rowGap, As.length),
  lineGap: f.field('lineGap', d.lineGap, As.length),
  chevron: f.field('chevron', d.chevron, As.length),
  detail: f.object('detail', d.detail, _textStyle),
  switchSize: f.object('switchSize', d.switchSize, _size),
  switchPadding: f.field('switchPadding', d.switchPadding, As.length),
  knob: f.field('knob', d.knob, As.length),
  doneGap: f.field('doneGap', d.doneGap, As.length),
  doneHeight: f.field('doneHeight', d.doneHeight, As.length),
);

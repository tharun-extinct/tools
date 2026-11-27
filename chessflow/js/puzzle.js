// Position editing deliberately bypasses move generation until recording begins.
function isPuzzleSetup() {
  return state.mode === 'puzzle' && state.puzzleStage === 'setup';
}

function resetPuzzleBoard(fen) {
  clearOpponentTimer();
  if (state.animFrameId) cancelAnimationFrame(state.animFrameId);
  state.activeAnimation = null;
  state.animFrameId = null;
  state.engine = new ChessEngine(fen);
  state.startFen = fen;
  state.moveHistory = [];
  state.currentPly = 0;
  state.customNotes = {};
  state.selectedSquare = null;
  state.boardDrag = null;
  state.legalMovesFromSelected = [];
  state.pendingPromotion = null;
  document.getElementById('promotionOverlay').classList.add('hidden');
  renderAll();
}

function startPuzzleCreation() {
  state.mode = 'puzzle';
  state.puzzleStage = 'setup';
  state.puzzleTool = 'move';
  state.puzzleInstructions = '';
  document.getElementById('saveSequenceTitleInput').value = 'New Puzzle';
  document.getElementById('saveSequenceSideSelect').value = 'w';
  pageDraft = { title: 'New Puzzle', side: 'w' };
  resetPuzzleBoard(START_FEN);
  enterStudioWorkspace('puzzle', 'coach');
  setCoachMessage('Arrange either colour freely. Choose a palette piece to place it, or use Erase. Drag a board piece outside the board to remove it. Then choose <strong>Record solution</strong>.', 'info');
}

function commitPuzzleEdit() {
  state.engine.epSquare = null;
  state.engine.halfMove = 0;
  state.engine.fullMove = 1;
  // Editing cannot establish a king or rook's move history; grant rights explicitly.
  state.engine.castling = { K: false, Q: false, k: false, q: false };
  state.startFen = state.engine.toFen();
  state.selectedSquare = null;
  state.legalMovesFromSelected = [];
  renderAll();
  savePageSession();
}

function movePuzzlePiece(from, to) {
  if (!isPuzzleSetup()) return;
  const piece = state.engine.board[from.r][from.c];
  state.engine.board[from.r][from.c] = null;
  if (to) state.engine.board[to.r][to.c] = piece;
  commitPuzzleEdit();
}

function editPuzzleSquare(r, c) {
  if (state.puzzleTool === 'erase') {
    state.engine.board[r][c] = null;
  } else if (/^[wb][kqrbnp]$/.test(state.puzzleTool)) {
    state.engine.board[r][c] = { color: state.puzzleTool[0], type: state.puzzleTool[1] };
  } else {
    if (state.selectedSquare) {
      movePuzzlePiece(state.selectedSquare, { r, c });
      return;
    }
    if (state.engine.board[r][c]) state.selectedSquare = { r, c };
    drawChessBoard();
    return;
  }
  commitPuzzleEdit();
}

function validatePuzzlePosition(engine) {
  const pieces = engine.board.flat().filter(Boolean);
  for (const color of ['w', 'b']) {
    if (pieces.filter(p => p.color === color && p.type === 'k').length !== 1) return 'Place exactly one king for each colour.';
    if (pieces.filter(p => p.color === color).length > 16 || pieces.filter(p => p.color === color && p.type === 'p').length > 8) return 'Each colour can have at most 16 pieces, including 8 pawns.';
  }
  if ([...engine.board[0], ...engine.board[7]].some(p => p?.type === 'p')) return 'Pawns cannot start on the first or eighth rank.';
  if (engine.inCheck(engine.turn === 'w' ? 'b' : 'w')) return 'The side that just moved cannot be in check. Adjust the position or the side to move.';
  for (const [right, color, r, c] of [['K', 'w', 7, 7], ['Q', 'w', 7, 0], ['k', 'b', 0, 7], ['q', 'b', 0, 0]]) {
    if (engine.castling[right] && !(engine.board[r][4]?.type === 'k' && engine.board[r][4]?.color === color && engine.board[r][c]?.type === 'r' && engine.board[r][c]?.color === color)) return 'Castling rights require the king and rook on their original squares.';
  }
  if (!engine.getLegalMovesWithoutSan().length) return 'The starting side needs at least one legal move to solve the puzzle.';
  return '';
}

function beginPuzzleSolution() {
  const error = validatePuzzlePosition(state.engine);
  if (error) { showToast(error, '⚠️'); return false; }
  state.startFen = state.engine.toFen();
  state.puzzleStage = 'solution';
  state.selectedSquare = null;
  state.moveHistory = [];
  state.customNotes = {};
  state.currentPly = 0;
  document.getElementById('saveSequenceSideSelect').value = state.engine.turn;
  setCoachMessage('Record the correct solution for both sides using legal moves. Add notes and save using the <strong>Save</strong> tab. Use <strong>Test solution</strong> to try the puzzle.', 'info');
  renderAll();
  savePageSession();
  return true;
}

function renderPuzzleEditor() {
  const panel = document.getElementById('puzzleEditor');
  if (!panel) return;
  panel.hidden = state.mode !== 'puzzle';
  if (state.mode !== 'puzzle') return;
  const setup = isPuzzleSetup();
  document.getElementById('puzzleSetupTools').hidden = !setup;
  document.getElementById('recordPuzzleSolutionBtn').hidden = !setup;
  document.getElementById('editPuzzlePositionBtn').hidden = setup;
  document.getElementById('testPuzzleBtn').hidden = setup;
  document.getElementById('puzzleStageLabel').textContent = setup ? '1. Set up position' : '2. Record solution';
  document.getElementById('puzzleTurnSelect').value = state.engine.turn;
  document.getElementById('puzzleInstructions').value = state.puzzleInstructions;
  document.querySelectorAll('[data-puzzle-tool]').forEach(btn => btn.setAttribute('aria-pressed', String(btn.dataset.puzzleTool === state.puzzleTool)));
  document.querySelectorAll('[data-castling]').forEach(input => { input.checked = state.engine.castling[input.dataset.castling]; });
  document.getElementById('activeOpeningTitle').textContent = document.getElementById('saveSequenceTitleInput').value || 'New Puzzle';
  document.getElementById('activeOpeningEco').textContent = setup ? 'Arrange pieces freely' : 'Record the correct continuation';
  const badge = document.getElementById('activeSideBadge');
  const side = new ChessEngine(state.startFen).turn;
  badge.textContent = side.toUpperCase();
  badge.dataset.side = side;
  badge.title = `${side === 'w' ? 'White' : 'Black'} to solve`;
  badge.setAttribute('aria-label', badge.title);
}

function bindPuzzleEvents() {
  document.getElementById('newPuzzleBtn').addEventListener('click', startPuzzleCreation);
  const palette = document.getElementById('puzzlePalette');
  for (const color of ['w', 'b']) {
    for (const type of ['k', 'q', 'r', 'b', 'n', 'p']) {
      const btn = document.createElement('button');
      btn.type = 'button';
      btn.dataset.puzzleTool = color + type;
      btn.textContent = PIECE_UNICODE[color][type];
      btn.title = `${color === 'w' ? 'White' : 'Black'} ${{ k: 'king', q: 'queen', r: 'rook', b: 'bishop', n: 'knight', p: 'pawn' }[type]}`;
      btn.setAttribute('aria-label', btn.title);
      palette.appendChild(btn);
    }
  }
  let paletteDrag = null;
  document.querySelectorAll('[data-puzzle-tool]').forEach(btn => {
    btn.addEventListener('click', () => {
      state.puzzleTool = btn.dataset.puzzleTool;
      state.selectedSquare = null;
      renderAll();
    });
    if (!/^[wb]/.test(btn.dataset.puzzleTool)) return;
    btn.addEventListener('pointerdown', e => {
      if (!isPuzzleSetup() || e.button !== 0 || !e.isPrimary) return;
      paletteDrag = { tool: btn.dataset.puzzleTool, id: e.pointerId };
      btn.setPointerCapture(e.pointerId);
    });
    btn.addEventListener('pointermove', e => {
      if (paletteDrag?.id !== e.pointerId) return;
      const rect = document.getElementById('chessBoardCanvas').getBoundingClientRect();
      state.boardDrag = { from: { r: -1, c: -1 }, piece: { color: paletteDrag.tool[0], type: paletteDrag.tool[1] }, x: (e.clientX - rect.left) / rect.width, y: (e.clientY - rect.top) / rect.height };
      drawChessBoard();
    });
    const stop = e => {
      if (paletteDrag?.id !== e.pointerId) return;
      const drag = paletteDrag;
      paletteDrag = null;
      state.boardDrag = null;
      const rect = document.getElementById('chessBoardCanvas').getBoundingClientRect();
      const x = (e.clientX - rect.left) / rect.width, y = (e.clientY - rect.top) / rect.height;
      if (e.type === 'pointerup' && isPuzzleSetup() && x >= 0 && x < 1 && y >= 0 && y < 1) {
        state.puzzleTool = drag.tool;
        const square = screenToBoard(Math.floor(y * 8), Math.floor(x * 8));
        editPuzzleSquare(square.r, square.c);
      }
      drawChessBoard();
    };
    btn.addEventListener('pointerup', stop);
    btn.addEventListener('pointercancel', stop);
    btn.addEventListener('lostpointercapture', stop);
  });
  document.getElementById('puzzleTurnSelect').addEventListener('change', e => { state.engine.turn = e.target.value; state.startFen = state.engine.toFen(); renderAll(); });
  document.querySelectorAll('[data-castling]').forEach(input => input.addEventListener('change', () => { state.engine.castling[input.dataset.castling] = input.checked; state.startFen = state.engine.toFen(); }));
  document.getElementById('clearPuzzleBoardBtn').addEventListener('click', () => resetPuzzleBoard('8/8/8/8/8/8/8/8 w - - 0 1'));
  document.getElementById('resetPuzzleBoardBtn').addEventListener('click', () => resetPuzzleBoard(START_FEN));
  document.getElementById('recordPuzzleSolutionBtn').addEventListener('click', beginPuzzleSolution);
  document.getElementById('editPuzzlePositionBtn').addEventListener('click', () => {
    if (state.moveHistory.length && !window.confirm('Editing the starting position clears the recorded solution. Continue?')) return;
    state.puzzleStage = 'setup';
    resetPuzzleBoard(state.startFen);
  });
  document.getElementById('puzzleInstructions').addEventListener('input', e => { state.puzzleInstructions = e.target.value; savePageSession(); });
  document.getElementById('testPuzzleBtn').addEventListener('click', () => {
    const seq = buildSequenceFromCurrentBoard();
    if (!seq.moves.length) { showToast('Record at least one solution move first.', '⚠️'); return; }
    state.repertoire.unshift(seq);
    persistRepertoire();
    state.mode = 'drill';
    state.allowNonBookMoves = false;
    renderNonBookMovesToggle();
    selectSequence(seq.id, { startAtBeginning: true });
    enterStudioWorkspace('drill', 'coach');
    showToast('Puzzle saved. Solve it in Drill Practice.');
  });
}

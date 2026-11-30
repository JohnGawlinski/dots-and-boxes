import 'dart:math';

/// Single line on the board, using the same coordinates as GamePage
class AiMove {
   final bool horizontal;
   final int row;
   final int col;

   const AiMove(this.horizontal, this.row, this.col);

   @override
   bool operator ==(Object other) =>
      other is AiMove &&
      other.horizontal == horizontal &&
      other.row == row &&
      other.col == col;

   @override
   int get hashCode => Object.hash(horizontal, row, col);
}

/// Read-only view of the board AI uses to view game
class AiBoard {
   final int gridSize;
   final Map<String, int> horizontalLines;
   final Map<String, int> verticalLines;

   const AiBoard(this.gridSize, this.horizontalLines, this.verticalLines);

   bool _h(int r, int c) => horizontalLines.containsKey('$r,$c');
   bool _v(int r, int c) => verticalLines.containsKey('$r,$c');

   /// Every line not drawn yet
   List<AiMove> availableMoves() {
      final moves = <AiMove>[];

      for (int r = 0; r < gridSize; r++) {
         for (int c = 0; c < gridSize - 1; c++) {
            if (!_h(r,c)) moves.add(AiMove(true, r, c));
         }
      }

      for (int r = 0; r < gridSize - 1; r++) {
         for (int c = 0; c < gridSize; c++) {
            if (!_v(r,c)) moves.add(AiMove(false, r, c));
         }
      }

      return moves;
   }

   /// How many of lines of a box are filled
   int boxSidesFilled(int r, int c) {
      int count = 0;
      if (_h(r,c)) count++;
      if (_h(r+1,c)) count++;
      if (_v(r,c)) count++;
      if (_v(r+1,c)) count++;
      return count;
   }

   /// Boxes that share this line
   List<List<int>> boxesTouching(AiMove move) {
      final touched = <List<int>>[];

      if (move.horizontal) {
         if (move.row-1 >= 0) touched.add([move.row-1, move.col]);
         if (move.row <= gridSize-2) touched.add([move.row, move.col]);
      } else {
         if (move.col-1 >= 0) touched.add([move.row, move.col-1]);
         if (move.col <= gridSize-2) touched.add([move.row, move.col]);
      }

      return touched;
   }

   /// Boxes completed by this line
   int boxesCompletedBy(AiMove move) {
      int count = 0;
      for (final box in boxesTouching(move)) {
         if (boxSidesFilled(box[0], box[1]) == 3) count++;
      }
      return count;
   }

   /// Lines missing in a box
   List<AiMove> missingSides(int r, int c) {
      final missing = <AiMove>[];

      if (!_h(r,c)) missing.add(AiMove(true, r, c));
      if (!_h(r+1,c)) missing.add(AiMove(true, r+1, c));
      if (!_v(r,c)) missing.add(AiMove(false, r, c));
      if (!_v(r,c+1)) missing.add(AiMove(false, r, c+1));

      return missing;
   }

   /// Unclaimed boxes remaining on the board
   int unclaimedBoxes() {

      int count = 0;
      for (int r = 0; r < gridSize-1; r++) {
         for (int c = 0; c < gridSize-1; c++) {
            if (boxSidesFilled(r,c) < 4) count++;
         }
      }

      return count;
   }

   bool givesThirdSide(AiMove move) {
      return boxesTouching(move).any((b) => boxSidesFilled(b[0], b[1]) == 2);
   }

   AiBoard after(AiMove move) {
      final h = Map<String, int>.from(horizontalLines);
      final v = Map<String, int>.from(verticalLines);

      if (move.horizontal) {
         h['${move.row},${move.col}'] = 0;
      } else {
         v['${move.row},${move.col}'] = 0;
      }

      return AiBoard(gridSize, h, v);
   }

   int sacrificeSize(AiMove move) {
      var sim = after(move);
      int taken = 0;

      while (true) {
        final next = sim.availableMoves().where((m) => sim.boxesCompletedBy(m) > 0).toList();
        
        if (next.isEmpty) break;

        taken+= sim.boxesCompletedBy(next.first);
        sim = sim.after(next.first);
      }

      return taken;
   }
}

/// AI levels - Previous levels build upon each other
class DotsBoxesAI {
    static const double attackMin = 0.2;
    static const double attackMax = 0.9;
    static const double attackStep = 0.05;
    static const double attackStart = 0.5;
    static const int doubleDealMinRemaining = 4;

    final int level;
    final Random _random;

    /// "AI Weight" is used to determine whether a scoring move is taken when
    /// a random roll is above the weight. A lower threshold means a more
    /// aggressive AI. It drops by the attackStep each pass on an attack and
    /// rises each attack.
    double attackThreshold = attackStart;

    DotsBoxesAI({required this.level, Random? random})
      : _random = random ?? Random();

    /// New Game
    void reset(){
      attackThreshold = attackStart;
    }

    AiMove? chooseMove(
      int gridSize,
      Map<String, int> horizontalLines,
      Map<String, int> verticalLines,
    )
    {
      final board = AiBoard(gridSize, horizontalLines, verticalLines);
      final moves = board.availableMoves();

      if (moves.isEmpty) return null;

      switch (level) {
        case 1:
          return level1Move(moves);
        case 2:
          return level2Move(moves, board);
        case 3:
          return level3Move(moves, board);
        case 4:
          return level4Move(moves, board);
      }
    }

    /// Level 1 - Basic Gameplay
    AiMove level1Move(List<AiMove> moves) {
      return moves[_random.nextInt(moves.length)];
    }

    /// Level 2 - Score Orientation
    AiMove level2Move(List<AiMove> moves, AiBoard board) {
      final scoring = scoringMoves(moves, board);

      if (scoring.isNotEmpty) {
         final best = board.boxesCompletedBy(scoring.first);
         final bestMoves = scoring
            .where((m) => board.boxesCompletedBy(m) == best)
            .toList();
         return level1Move(bestMoves);
      }

      return level1Move(moves);
    }

    /// Level 3 - Chaining
    AiMove level3Move(List<AiMove> moves, AiBoard board) {
      final scoring = scoringMoves(moves, board);
      final declined = <AiMove>{};

      for (final move in scoring) {
         final roll = _random.nextDouble();
            
         if (roll > attackThreshold) {
            /// Attack Success
            attackThreshold = min(attackMax, attackThreshold + attackStep);
            return move;
         } else {
            /// Attack Failed
            attackThreshold = max(attackMin, attackThreshold - attackStep);
            declined.add(move);
         }
      }

      final remaining = moves.where((m) => !declined.contains(m)).toList();

      /// Only Scoring Moves rejected remain
      if (remaining.isEmpty) {
         return level1Move(declined.toList());
      }

      return level2Move(remaining, board);
    }

    /// Level 4 - Sacrifice by Double-Dealing and Double-Crossing
    AiMove level4Move(List<AiMove> moves, AiBoard board) {
        final scoring = scoringMoves(moves, board);
  
        if (scoring.isNotEmpty) {
          final doubleDeal = doubleDealMove(scoring, board);
          if (doubleDeal != null) return doubleDeal;

          return level2Move(moves, board);
        }
  
        final safe = moves.where((m) => !board.givesThirdSide(m)).toList();
        if (safe.isNotEmpty) return level1Move(safe);

        int smallest = 1 << 30;
        var cheapest = <AiMove>[];

        for (final move in moves) {
          final size = board.sacrificeSize(move);

          if (size < smallest) {
            smallest = size;
            cheapest = [move];
          } else if (size == smallest) {
            cheapest.add(move);
          }
        }

        return level1Move(cheapest);
    }

    AiMove? doubleDealMove(List<AiMove> scoring, AiBoard board) {
      for (final move in moves) {
        if (scoring.length != 1) return null;

        final take = scoring.first;
        if (board.boxesCompletedBy(take) != 1) return null;

        final touching = board.boxesTouching(take);
        final last = touching.firstWhere((b) => board.boxSidesFilled(b[0], b[1]) == 3);

        final others = touching.where((b) => b[0] != last[0] || b[1] != last[1]).toList();

        if (others.isEmpty) return null;

        final next = others.first;
        if (board.boxSidesFilled(next[0], next[1]) != 2) return null;

        final far = board.missingSides(next[0], next[1]).where((m) => m != take).toList();

        if (far.length != 1) return null;

        final farLine = far.first;

        for (final box in board.boxesTouching(farLine)) {
          if (box[0] == next[0] && box[1] == next[1]) continue;

          if (board.boxSidesFilled(box[0], box[1]) >= 2) return null;
        }

        if (board.unclaimedBoxes()-2 < doubleDealMinRemaining) return null;

        return farLine;
      }
    }

    /// Moves that complete at least one box, with most coming first
    List<AiMove> scoringMoves(List<AiMove> moves, AiBoard board) {
      final scoring = moves.where((m) => board.boxesCompletedBy(m) > 0).toList();

      scoring.sort((a,b) => board.boxesCompletedBy(b).compareTo(board.boxesCompletedBy(a)),);

      return scoring;
    }
  }

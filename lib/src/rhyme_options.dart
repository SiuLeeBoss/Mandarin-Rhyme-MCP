enum RhymeGranularity { finalOnly, finalAndTone, broad }

class RhymeOptions {
  final RhymeGranularity granularity;
  final bool preferLastHanCharacter;

  const RhymeOptions({
    this.granularity = RhymeGranularity.finalOnly,
    this.preferLastHanCharacter = true,
  });
}

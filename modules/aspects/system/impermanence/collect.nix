# Wires the `persist`/`cache` quirks of a host's aspects into environment.persistence.
{
  den.aspects.system.impermanence.collect = {
    nixos =
      {
        persist,
        cache,
        lib,
        ...
      }:
      let
        merge = entries: {
          directories = entries |> lib.concatMap (e: e.directories or [ ]) |> lib.unique;
          files = entries |> lib.concatMap (e: e.files or [ ]) |> lib.unique;
        };
      in
      {
        environment.persistence."/persist" = merge persist;
        environment.persistence."/cache" = merge cache;
      };
  };
}

import React from "react";
import { Composition } from "remotion";
import { MergeConflictTrailer } from "./Trailer";

export const RemotionRoot: React.FC = () => {
  return (
    <Composition
      id="MergeConflictTrailer"
      component={MergeConflictTrailer}
      durationInFrames={1080}
      fps={30}
      width={1280}
      height={720}
    />
  );
};

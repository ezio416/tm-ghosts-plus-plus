namespace Ghosts_PP {
    shared class CheckpointIxTime {
        uint32 CheckpointIndex;
        int64  Time;
        CheckpointIxTime(uint ix, int64 t) {
            CheckpointIndex = ix;
            Time = t;
        }
    }
}

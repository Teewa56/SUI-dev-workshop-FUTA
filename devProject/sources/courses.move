module school_mang_system::courses {
    use std::string;
    use sui::object::UID;

    public struct Course has key, store {
        pub id: UID,
        pub code: string::String,
        pub title: string::String,
        pub unit: u64
    }

    public fun new_course(id: UID, code: string::String, title: string::String, unit: u64): Course {
        Course { id, code, title, unit }
    }
}
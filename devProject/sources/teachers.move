module school_mang_system::teachers {
    use std::string;
    use std::vector;
    use sui::object::UID;

    public struct Teacher has key, store {
        pub id: UID,
        pub owner: address,
        pub name: string::String,
        pub courses_taking: vector<string::String>, // course codes
    }

    public fun new_teacher(id: UID, owner: address, name: string::String): Teacher {
        Teacher {
            id,
            owner,
            name,
            courses_taking: vector::empty<string::String>()
        }
    }

    public fun add_course_to_teacher(teacher: &mut Teacher, course_code: string::String) {
        // Guard against duplicates on teacher's own list
        let len = vector::length(&teacher.courses_taking);
        let mut i = 0;
        while (i < len) {
            let existing = &vector::borrow(&teacher.courses_taking, i);
            if (string::equal(existing, &course_code)) {
                // already assigned to this teacher — nothing to do
                return;
            };
            i = i + 1;
        };
        vector::push_back(&mut teacher.courses_taking, course_code);
    }

    public fun has_course(teacher: &Teacher, course_code: &string::String): bool {
        let len = vector::length(&teacher.courses_taking);
        let mut i = 0;
        while (i < len) {
            let existing = &vector::borrow(&teacher.courses_taking, i);
            if (string::equal(existing, course_code)) {
                return true;
            };
            i = i + 1;
        };
        false
    }
}
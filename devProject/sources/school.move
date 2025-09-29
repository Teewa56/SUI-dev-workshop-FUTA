module school_mang_system::school {
    use std::string;
    use std::vector;
    use sui::table;
    use sui::object::UID;
    use std::signer;
    use std::address;
    use school_mang_system::students;
    use school_mang_system::teachers;
    use school_mang_system::courses;

    const E_NOT_FOUND: u64 = 100;
    const E_ALREADY_ASSIGNED_TO_THIS_TEACHER: u64 = 101;
    const E_ALREADY_ASSIGNED_TO_ANOTHER_TEACHER: u64 = 102;
    const E_STUDENT_EXISTS: u64 = 103;
    const E_TEACHER_EXISTS: u64 = 104;
    const E_COURSE_EXISTS: u64 = 105;

    /// Stores global school data
    public struct SchoolInfo has key, store {
        pub id: UID,
        pub students: table::Table<address, students::Student>,
        pub teachers: table::Table<address, teachers::Teacher>,
        pub courses: table::Table<string::String, courses::Course>,            // course code -> Course
        pub assigned_courses: table::Table<string::String, address>,         // course code -> teacher address
        pub released: bool
    }

    /// Initialize a SchoolInfo (call once)
    public entry fun init(admin: &signer) {
        let admin_addr = signer::address_of(admin);
        // create the SchoolInfo object and publish under admin
        let id = object::new(admin);
        let s = SchoolInfo {
            id,
            students: table::new<string::String, students::Student>(),
            teachers: table::new<string::String, teachers::Teacher>(), // note: table key type adjusted below when used
            courses: table::new<string::String, courses::Course>(),
            assigned_courses: table::new<string::String, address>(),
            released: false
        };
        move_to(s, admin);
    }

    /// Register a student (address must be unique)
    public entry fun register_student(admin: &signer, school_ref: &mut SchoolInfo, student_addr: address, name: string::String) {
        // If already exists, abort
        if (table::contains(&school_ref.students, &student_addr)) {
            abort E_STUDENT_EXISTS;
        };
        let id = object::new(admin);
        let s = students::new_student(id, student_addr, name);
        table::add(&mut school_ref.students, student_addr, s);
    }

    /// Register a teacher (address must be unique)
    public entry fun register_teacher(admin: &signer, school_ref: &mut SchoolInfo, teacher_addr: address, name: string::String) {
        if (table::contains(&school_ref.teachers, &teacher_addr)) {
            abort E_TEACHER_EXISTS;
        };
        let id = object::new(admin);
        let t = teachers::new_teacher(id, teacher_addr, name);
        table::add(&mut school_ref.teachers, teacher_addr, t);
    }

    /// Create a course in the global registry
    public entry fun create_course(admin: &signer, school_ref: &mut SchoolInfo, code: string::String, title: string::String, unit: u64) {
        if (table::contains(&school_ref.courses, &code)) {
            abort E_COURSE_EXISTS;
        };
        let id = object::new(admin);
        let c = courses::new_course(id, code.clone(), title, unit);
        table::add(&mut school_ref.courses, code, c);
    }

    /// Assign a course to a teacher with checks:
    ///  - teacher doesn't already have the course
    ///  - no other teacher has been assigned that course
    public entry fun assign_course_to_teacher(
        _admin: &signer,
        school_ref: &mut SchoolInfo,
        teacher_addr: address,
        course_code: string::String
    ) {
        // check teacher exists
        if (!table::contains(&school_ref.teachers, &teacher_addr)) {
            abort E_NOT_FOUND;
        };

        // check course exists
        if (!table::contains(&school_ref.courses, &course_code)) {
            abort E_NOT_FOUND;
        };

        // check assigned_courses table if someone else already has it
        if (table::contains(&school_ref.assigned_courses, &course_code)) {
            let existing_teacher = table::borrow(&school_ref.assigned_courses, &course_code);
            if (*existing_teacher != teacher_addr) {
                abort E_ALREADY_ASSIGNED_TO_ANOTHER_TEACHER;
            } else {
                // already assigned to this teacher - nothing to do
                return;
            }
        };

        // borrow teacher and check teacher list
        let teacher_ref = table::borrow_mut(&mut school_ref.teachers, &teacher_addr);
        if (teachers::has_course(teacher_ref, &course_code)) {
            abort E_ALREADY_ASSIGNED_TO_THIS_TEACHER;
        };

        // Register the mapping: course_code -> teacher_addr
        table::add(&mut school_ref.assigned_courses, course_code.clone(), teacher_addr);

        // push to teacher struct
        teachers::add_course_to_teacher(teacher_ref, course_code);
    }

    /// Enroll a course for a particular student (adds course record to student)
    public entry fun enroll_student_in_course(admin: &signer, school_ref: &mut SchoolInfo, student_addr: address, course_code: string::String) {
        // Check student exists
        if (!table::contains(&school_ref.students, &student_addr)) {
            abort E_NOT_FOUND;
        };
        // Check course exists
        if (!table::contains(&school_ref.courses, &course_code)) {
            abort E_NOT_FOUND;
        };
        let course_ref = table::borrow(&school_ref.courses, &course_code);
        let mut sref = table::borrow_mut(&mut school_ref.students, &student_addr);
        students::add_course(&mut sref, course_code, course_ref.unit);
    }

    /// Lecturer (or admin) sets a score for a student in a course
    public entry fun set_student_score(admin: &signer, school_ref: &mut SchoolInfo, student_addr: address, course_code: string::String, score: u64) {
        if (!table::contains(&school_ref.students, &student_addr)) {
            abort E_NOT_FOUND;
        };
        let mut sref = table::borrow_mut(&mut school_ref.students, &student_addr);
        students::set_score(&mut sref, &course_code, score);
    }

    /// Release results: compute GPA for each student and update CGPA.
    /// GPA calculation uses points (grade_point * unit).
    /// Note: to avoid fractional math we compute as integers:
    ///   gpa = floor(total_points / total_units)
    public entry fun release_results(admin: &signer, school_ref: &mut SchoolInfo) {
        // iterate student keys
        let keys = table::keys(&school_ref.students);
        let len = vector::length(&keys);
        let mut i = 0;
        while (i < len) {
            let student_addr = *vector::borrow(&keys, i);

            let mut sref = table::borrow_mut(&mut school_ref.students, &student_addr);

            // compute total points & units for the student's current courses
            let (tp_u128, tu_u128) = students::compute_points_and_units(&sref);

            if (tu_u128 > 0u128) {
                // compute semester GPA as integer: floor(total_points / total_units)
                let semester_gpa = (tp_u128 / tu_u128) as u64;

                // Update student's current_gpa
                sref.current_gpa = semester_gpa;

                // Update CGPA:
                // cgpa = floor( (cgpa * completed_units + total_points) / (completed_units + total_units) )
                let prev_total_points = u128::from(sref.cgpa) * u128::from(sref.completed_units);
                let new_total_points = prev_total_points + tp_u128;
                let new_total_units = u128::from(sref.completed_units) + tu_u128;
                if (new_total_units > 0u128) {
                    let new_cgpa = (new_total_points / new_total_units) as u64;
                    sref.cgpa = new_cgpa;
                    sref.completed_units = sref.completed_units + (tu_u128 as u64);
                };
            } else {
                // no courses/units: leave GPA/CGPA unchanged
            };

            i = i + 1;
        };

        // Mark released
        school_ref.released = true;
    }

    /// View a student's course records (read-only)
    public fun view_student_courses(school_ref: &SchoolInfo, student_addr: address): &vector<students::CourseRecord> acquires SchoolInfo {
        if (!table::contains(&school_ref.students, &student_addr)) {
            abort E_NOT_FOUND;
        };
        let sref = table::borrow(&school_ref.students, &student_addr);
        &sref.courses
    }

    /// Helper: get student's GPA and CGPA
    public fun get_student_gpas(school_ref: &SchoolInfo, student_addr: address): (u64, u64, u64) acquires SchoolInfo {
        if (!table::contains(&school_ref.students, &student_addr)) {
            abort E_NOT_FOUND;
        };
        let sref = table::borrow(&school_ref.students, &student_addr);
        (sref.current_gpa, sref.cgpa, sref.completed_units)
    }
}